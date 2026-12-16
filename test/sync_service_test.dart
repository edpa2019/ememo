import 'dart:convert';

import 'package:ememo/core/storage/credential_store.dart';
import 'package:ememo/core/storage/key_value_store.dart';
import 'package:ememo/core/sync/sync_service.dart';
import 'package:ememo/core/sync/webdav_client.dart';
import 'package:ememo/domain/models/app_data.dart';
import 'package:ememo/domain/models/task.dart';
import 'package:ememo/domain/models/task_list.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _account = WebDavAccount(
  baseUrl: 'https://dav.example.com/dav/',
  remotePath: 'eMemo/eMemo-sync.json',
  username: 'me@example.com',
  password: 'app-password',
);

const _filePath = '/dav/eMemo/eMemo-sync.json';

TaskListModel _list(String id, {String name = '清单'}) => TaskListModel(
  id: id,
  name: name,
  colorValue: 0xFF2564CF,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
);

TaskModel _task(String id, String title, {String listId = 'list'}) => TaskModel(
  id: id,
  listId: listId,
  title: title,
  createdAt: DateTime.utc(2026, 1, 1, 9),
  updatedAt: DateTime.utc(2026, 1, 1, 9),
);

AppData _data({List<TaskModel>? tasks}) =>
    AppData(lists: [_list('list')], tasks: tasks ?? const []);

class _FakeDav {
  final Map<String, String> files = <String, String>{};
  final Map<String, String> etags = <String, String>{};
  final List<String> log = <String>[];
  int _revision = 0;
  Future<http.Response?> Function(http.Request request)? onPut;
  int? forcedGetStatus;

  String get etag => etags[_filePath] ?? '';

  void seed(AppData data, {String etag = '"seed"'}) {
    files[_filePath] = jsonEncode(data.toJson());
    etags[_filePath] = etag;
  }

  Future<http.Response> handle(http.Request request) async {
    log.add('${request.method} ${request.url.path}');
    if (request.method == 'MKCOL') return http.Response('', 201);
    if (request.method == 'PROPFIND') return http.Response('', 207);
    if (forcedGetStatus != null) {
      return http.Response('', forcedGetStatus!);
    }
    if (request.method == 'GET') {
      if (!files.containsKey(_filePath)) return http.Response('', 404);
      return http.Response(
        files[_filePath]!,
        200,
        headers: {
          'content-type': 'application/json; charset=utf-8',
          'etag': etags[_filePath]!,
        },
      );
    }
    if (request.method == 'PUT') {
      if (onPut != null) {
        final custom = await onPut!(request);
        if (custom != null) return custom;
      }
      final ifMatch =
          request.headers['if-match'] ?? request.headers['If-Match'];
      final ifNoneMatch =
          request.headers['if-none-match'] ?? request.headers['If-None-Match'];
      if (ifMatch != null && ifMatch != etags[_filePath]) {
        return http.Response('', 412);
      }
      if (ifNoneMatch == '*' && files.containsKey(_filePath)) {
        return http.Response('', 412);
      }
      _revision++;
      files[_filePath] = request.body;
      etags[_filePath] = '"rev-$_revision"';
      return http.Response(
        '',
        files.containsKey(_filePath) ? 201 : 201,
        headers: {'etag': etags[_filePath]!},
      );
    }
    return http.Response('', 405);
  }
}

({SyncService service, MemoryKeyValueStore store}) _service(_FakeDav dav) {
  final store = MemoryKeyValueStore();
  final client = WebDavClient(
    account: _account,
    httpClient: MockClient(dav.handle),
  );
  return (service: SyncService(client: client, store: store), store: store);
}

void main() {
  group('WebDavClient', () {
    test('builds encoded URLs and reports auth failures', () async {
      final dav = _FakeDav();
      final client = WebDavClient(
        account: _account.copyWith(remotePath: '/eMemo/中文 文件.json'),
        httpClient: MockClient(dav.handle),
      );
      expect(
        client.fileUri.toString(),
        'https://dav.example.com/dav/eMemo/%E4%B8%AD%E6%96%87%20%E6%96%87%E4%BB%B6.json',
      );
      await client.testConnection();
      expect(dav.log, contains('PROPFIND /dav/'));

      dav.forcedGetStatus = 401;
      expect(
        () => client.download(),
        throwsA(
          isA<WebDavException>().having((e) => e.statusCode, 'status', 401),
        ),
      );
    });

    test(
      'normalizes missing trailing slash and leading slash in account path',
      () {
        final admin = _account.copyWith(
          baseUrl: 'https://dav.example.com/dav',
          remotePath: '/Folder/data.json',
        );
        final client = WebDavClient(account: admin);
        expect(
          client.fileUri.toString(),
          'https://dav.example.com/dav/Folder/data.json',
        );
        client.close();
      },
    );
  });

  group('SyncService', () {
    test(
      'creates a new remote file with If-None-Match and saves the merge base',
      () async {
        final dav = _FakeDav();
        final local = _data(tasks: [_task('local', '本地任务')]);
        final (:service, :store) = _service(dav);

        final result = await service.synchronize(
          local: local,
          clock: DateTime.utc(2026, 1, 10),
        );
        expect(result.ok, isTrue, reason: result.message);
        expect(result.conflicts, 0);
        expect(dav.files[_filePath], isNotNull);
        expect(dav.files[_filePath], contains('本地任务'));
        expect(dav.log.where((entry) => entry.startsWith('PUT')), hasLength(1));
        expect(await store.read(kSyncBaseKey), contains('本地任务'));
        expect(result.data!.tasks.single.id, 'local');
      },
    );

    test(
      'three-way merges local and remote additions with an If-Match update',
      () async {
        final dav = _FakeDav();
        final base = _data(tasks: [_task('base', '基础任务')]);
        final local = _data(
          tasks: [_task('base', '基础任务'), _task('local', '本地任务')],
        );
        final remote = _data(
          tasks: [_task('base', '基础任务'), _task('remote', '远端任务')],
        );
        dav.seed(remote, etag: '"e1"');
        final (:service, :store) = _service(dav);
        await store.write(kSyncBaseKey, jsonEncode(base.toJson()));

        final result = await service.synchronize(
          local: local,
          clock: DateTime.utc(2026, 1, 10),
        );
        expect(result.ok, isTrue, reason: result.message);
        expect(result.conflicts, 0);

        final uploaded = AppData.fromJson(
          Map<String, dynamic>.from(jsonDecode(dav.files[_filePath]!) as Map),
        );
        expect(uploaded.tasks.map((t) => t.id).toSet(), {
          'base',
          'local',
          'remote',
        });
        expect(dav.etag, '"rev-1"');
        final savedBase = AppData.fromJson(
          Map<String, dynamic>.from(
            jsonDecode((await store.read(kSyncBaseKey))!) as Map,
          ),
        );
        expect(savedBase.tasks.map((t) => t.id).toSet(), {
          'base',
          'local',
          'remote',
        });
      },
    );

    test(
      'retries on 412 with a fresh download and eventually succeeds',
      () async {
        final dav = _FakeDav();
        dav.seed(_data(tasks: [_task('remote1', '远端第一版')]), etag: '"e1"');
        final remote2 = _data(tasks: [_task('remote2', '远端第二版')]);
        var putCount = 0;
        dav.onPut = (request) async {
          putCount++;
          if (putCount == 1) {
            // Another device wrote in between: reject and advance the server.
            dav.seed(remote2, etag: '"e2"');
            return http.Response('', 412);
          }
          return null; // fall back to the default handler
        };
        final local = _data(tasks: [_task('local', '本地任务')]);
        final (:service, :store) = _service(dav);

        final result = await service.synchronize(
          local: local,
          clock: DateTime.utc(2026, 1, 10),
        );
        expect(result.ok, isTrue, reason: result.message);
        expect(putCount, 2);
        expect(dav.log.where((entry) => entry.startsWith('GET')), hasLength(2));
        expect(dav.log.where((entry) => entry.startsWith('PUT')), hasLength(2));
        final uploaded = AppData.fromJson(
          Map<String, dynamic>.from(jsonDecode(dav.files[_filePath]!) as Map),
        );
        expect(uploaded.tasks.map((t) => t.id).toSet(), {'local', 'remote2'});
        expect(await store.read(kSyncBaseKey), contains('远端第二版'));
      },
    );

    test(
      'force overwrite replaces remote content without merging old records',
      () async {
        final dav = _FakeDav();
        dav.seed(_data(tasks: [_task('oldRemote', '旧远端任务')]), etag: '"e1"');
        final local = _data(tasks: [_task('fresh', '新数据')]);
        final (:service, :store) = _service(dav);
        await store.write(kSyncBaseKey, jsonEncode(dav.files[_filePath]!));

        final result = await service.synchronize(
          local: local,
          clock: DateTime.utc(2026, 1, 10),
          forceOverwriteRemote: true,
        );
        expect(result.ok, isTrue, reason: result.message);
        final uploaded = AppData.fromJson(
          Map<String, dynamic>.from(jsonDecode(dav.files[_filePath]!) as Map),
        );
        expect(uploaded.tasks.map((t) => t.id), ['fresh']);
        expect(await store.read(kSyncBaseKey), isNot(contains('旧远端任务')));
      },
    );

    test('missing remote file is not treated as remote deletion', () async {
      final dav = _FakeDav();
      // No remote file at all, but an old base exists locally.
      final fullLocal = _data(
        tasks: [_task('old', '旧任务'), _task('new', '新任务')],
      );
      final oldBase = _data(tasks: [_task('old', '旧任务')]);
      final (:service, :store) = _service(dav);
      await store.write(kSyncBaseKey, jsonEncode(oldBase.toJson()));

      final result = await service.synchronize(
        local: fullLocal,
        clock: DateTime.utc(2026, 1, 10),
      );
      expect(result.ok, isTrue, reason: result.message);
      final uploaded = AppData.fromJson(
        Map<String, dynamic>.from(jsonDecode(dav.files[_filePath]!) as Map),
      );
      expect(uploaded.tasks.map((t) => t.id).toSet(), {'old', 'new'});
    });

    test(
      'corrupt remote JSON fails safely and does not touch base storage',
      () async {
        final dav = _FakeDav();
        dav.files[_filePath] = '{not valid json';
        dav.etags[_filePath] = '"bad"';
        final (:service, :store) = _service(dav);
        await store.write(kSyncBaseKey, 'sentinel');

        final result = await service.synchronize(
          local: _data(),
          clock: DateTime.utc(2026, 1, 10),
        );
        expect(result.ok, isFalse);
        expect(result.data, isNull);
        expect(result.message, contains('JSON'));
        expect(dav.log.where((entry) => entry.startsWith('PUT')), isEmpty);
        expect(await store.read(kSyncBaseKey), 'sentinel');
      },
    );

    test('HTTP errors become readable failure messages', () async {
      final dav = _FakeDav()..forcedGetStatus = 401;
      final (:service, :store) = _service(dav);
      final result = await service.synchronize(
        local: _data(),
        clock: DateTime.utc(2026, 1, 10),
      );
      expect(result.ok, isFalse);
      expect(result.message, contains('账号或应用密码无效'));
    });
  });
}
