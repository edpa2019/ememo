import 'dart:convert';

import 'package:ememo/core/storage/credential_store.dart';
import 'package:ememo/core/storage/key_value_store.dart';
import 'package:ememo/core/sync/sync_service.dart';
import 'package:ememo/core/sync/webdav_client.dart';
import 'package:ememo/domain/backup_codec.dart';
import 'package:ememo/domain/models/app_data.dart';
import 'package:ememo/domain/models/task.dart';
import 'package:ememo/state/app_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/test_support.dart';

const _account = WebDavAccount(
  baseUrl: 'https://dav.example.com/dav/',
  remotePath: 'eMemo/eMemo-sync.json',
  username: 'me@example.com',
  password: 'app-password',
);

class _ControllerDav {
  String? file;
  String etag = '"e0"';
  int revision = 0;
  int getCount = 0;
  int putCount = 0;

  AppData? readDocument() {
    final raw = file;
    if (raw == null) return null;
    return AppData.fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
  }

  void publish(AppData data) {
    file = jsonEncode(data.toJson());
    revision++;
    etag = '"c$revision"';
  }

  Future<http.Response> handle(http.Request request) async {
    if (request.method == 'MKCOL') return http.Response('', 201);
    if (request.method == 'PROPFIND') return http.Response('', 207);
    if (request.method == 'GET') {
      getCount++;
      if (file == null) return http.Response('', 404);
      return http.Response(
        file!,
        200,
        headers: {
          'content-type': 'application/json; charset=utf-8',
          'etag': etag,
        },
      );
    }
    if (request.method == 'PUT') {
      putCount++;
      revision++;
      file = request.body;
      etag = '"c$revision"';
      return http.Response('', 201, headers: {'etag': etag});
    }
    return http.Response('', 405);
  }
}

({
  AppController controller,
  MemoryKeyValueStore store,
  _ControllerDav dav,
  TestClock clock,
  RecordingReminders reminders,
  MemoryCredentialStore credentials,
})
_createSyncController({
  MemoryCredentialStore? credentials,
  _ControllerDav? dav,
}) {
  final store = MemoryKeyValueStore();
  final remote = dav ?? _ControllerDav();
  final creds = credentials ?? MemoryCredentialStore(_account);
  final clock = TestClock(DateTime(2026, 1, 5, 10));
  final reminders = RecordingReminders();
  final controller = AppController(
    store: store,
    credentialStore: creds,
    reminders: reminders,
    clock: clock.call,
    allowWebDav: true,
    syncServiceFactory: (account) => SyncService(
      client: WebDavClient(
        account: account,
        httpClient: MockClient(remote.handle),
      ),
      store: store,
    ),
  );
  addTearDown(controller.dispose);
  return (
    controller: controller,
    store: store,
    dav: remote,
    clock: clock,
    reminders: reminders,
    credentials: creds,
  );
}

TaskModel _remoteTask(String id, String title, String listId) => TaskModel(
  id: id,
  listId: listId,
  title: title,
  createdAt: DateTime.utc(2026, 1, 4),
  updatedAt: DateTime.utc(2026, 1, 4),
);

void main() {
  test(
    'controller syncs empty state, pushes local edits and merges remote edits',
    () async {
      final f = _createSyncController();
      final controller = f.controller;
      await controller.initialize();

      var result = await controller.syncNow();
      expect(result?.ok, isTrue, reason: result?.message);
      expect(controller.syncStatus, SyncStatus.success);
      expect(f.dav.file, isNotNull);
      expect(controller.data.tasks, isEmpty);

      final local = controller.addTaskInCurrentView('本地任务')!;
      result = await controller.syncNow();
      expect(result?.ok, isTrue, reason: result?.message);
      expect(f.dav.file, contains('本地任务'));
      expect(controller.lastSyncAt, f.clock.value);

      // Simulate another device adding a task and publishing it directly.
      final remoteDoc = f.dav.readDocument()!;
      final listId = remoteDoc.activeLists.single.id;
      final withRemote = remoteDoc.copyWith(
        tasks: [...remoteDoc.tasks, _remoteTask('remote-new', '远端新增', listId)],
      );
      f.dav.publish(withRemote);

      final local2 = controller.addTaskInCurrentView('第二项本地任务')!;
      result = await controller.syncNow();
      expect(result?.ok, isTrue, reason: result?.message);
      expect(result?.conflicts, 0);

      final titles = controller.data.tasks.map((task) => task.title).toSet();
      expect(titles, containsAll(['本地任务', '第二项本地任务', '远端新增']));
      expect(controller.data.taskById(local.id), isNotNull);
      expect(controller.data.taskById(local2.id), isNotNull);
      expect(controller.data.taskById('remote-new'), isNotNull);
      expect(f.dav.readDocument()!.tasks.map((t) => t.title).toSet(), titles);
    },
  );

  test('restore backup force-overwrites the remote copy and clears the pending flag', () async {
    final f = _createSyncController();
    final controller = f.controller;
    await controller.initialize();
    await controller.syncNow();

    final kept = controller.addTaskInCurrentView('保留任务')!;
    await controller.syncNow();
    final backup = BackupCodec.decode(controller.buildBackupJson());

    // Local and remote both get content that must disappear after restore.
    controller.addTaskInCurrentView('待替换本地任务');
    await controller.syncNow();

    final remoteDoc = f.dav.readDocument()!;
    final listId = remoteDoc.activeLists.single.id;
    f.dav.publish(
      remoteDoc.copyWith(
        tasks: [
          ...remoteDoc.tasks,
          _remoteTask('remote-extra', '远端额外任务', listId),
        ],
      ),
    );

    await controller.restoreBackup(backup);
    // Join or complete whatever sync restoreBackup started, then confirm a
    // follow-up sync is stable.
    await controller.syncNow();
    await controller.syncNow();

    final uploaded = f.dav.readDocument()!;
    expect(uploaded.tasks.map((task) => task.title).toList(), ['保留任务']);
    expect(controller.data.tasks.map((task) => task.title).toList(), ['保留任务']);
    expect(controller.data.taskById(kept.id), isNotNull);
    expect(
      controller.data.tasks.any((task) => task.title == '待替换本地任务'),
      isFalse,
    );
    expect(
      controller.data.tasks.any((task) => task.title == '远端额外任务'),
      isFalse,
    );
    expect(await f.store.read(kPendingForceOverwriteKey), isNull);
    expect(controller.syncStatus, SyncStatus.success);
  });

  test(
    'saving and clearing WebDAV account toggles sync configuration',
    () async {
      final creds = MemoryCredentialStore();
      final f = _createSyncController(credentials: creds);
      final controller = f.controller;
      await controller.initialize();

      expect(controller.canSync, isFalse);
      expect(controller.syncStatus, SyncStatus.notConfigured);
      expect(await controller.syncNow(manual: true), isNull);
      expect(controller.syncMessage, contains('尚未配置'));

      await controller.saveWebDavAccount(
        const WebDavAccount(
          baseUrl: 'https://dav.example.com/dav',
          remotePath: '/eMemo/eMemo-sync.json',
          username: ' me@example.com ',
          password: 'app-password',
        ),
      );
      expect(controller.canSync, isTrue);
      final saved = await creds.load();
      expect(saved?.baseUrl, 'https://dav.example.com/dav/');
      expect(saved?.remotePath, 'eMemo/eMemo-sync.json');
      expect(saved?.username, 'me@example.com');

      final result = await controller.syncNow();
      expect(result?.ok, isTrue, reason: result?.message);
      expect(f.dav.file, isNotNull);

      await controller.clearWebDavAccount();
      expect(controller.canSync, isFalse);
      expect(controller.syncStatus, SyncStatus.notConfigured);
      expect(await creds.load(), isNull);
      final afterClear = await controller.syncNow(manual: true);
      expect(afterClear, isNull);
      expect(controller.syncMessage, contains('尚未配置'));
    },
  );
}
