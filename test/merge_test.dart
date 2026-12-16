import 'dart:convert';

import 'package:ememo/domain/merge.dart';
import 'package:ememo/domain/models/app_data.dart';
import 'package:ememo/domain/models/memo.dart';
import 'package:ememo/domain/models/task.dart';
import 'package:ememo/domain/models/task_list.dart';
import 'package:flutter_test/flutter_test.dart';

TaskListModel _list(
  String id, {
  String name = '清单',
  DateTime? updatedAt,
  DateTime? deletedAt,
}) {
  final created = DateTime.utc(2026, 1, 1, 8);
  return TaskListModel(
    id: id,
    name: name,
    colorValue: 0xFF2564CF,
    createdAt: created,
    updatedAt: updatedAt ?? created,
    deletedAt: deletedAt,
  );
}

TaskModel _task(
  String id, {
  String listId = 'list',
  String title = '任务',
  DateTime? updatedAt,
  DateTime? deletedAt,
}) {
  final created = DateTime.utc(2026, 1, 1, 9);
  return TaskModel(
    id: id,
    listId: listId,
    title: title,
    createdAt: created,
    updatedAt: updatedAt ?? created,
    deletedAt: deletedAt,
  );
}

MemoModel _memo(
  String id, {
  String title = '备忘录',
  String body = '正文',
  DateTime? updatedAt,
  DateTime? deletedAt,
}) {
  final created = DateTime.utc(2026, 1, 1, 10);
  return MemoModel(
    id: id,
    title: title,
    body: body,
    createdAt: created,
    updatedAt: updatedAt ?? created,
    deletedAt: deletedAt,
  );
}

AppData _data({
  List<TaskListModel>? lists,
  List<TaskModel>? tasks,
  List<MemoModel>? memos,
}) {
  return AppData(
    lists: lists ?? [_list('list')],
    tasks: tasks ?? const [],
    memos: memos ?? const [],
  );
}

String _canonical(AppData data) => jsonEncode(data.toJson());

void main() {
  group('mergeSnapshots', () {
    final baseTime = DateTime.utc(2026, 1, 2, 10);
    final remoteTime = DateTime.utc(2026, 1, 3, 10);
    final localTime = DateTime.utc(2026, 1, 4, 10);

    test(
      'one-sided local change is kept and remote-only change is adopted',
      () {
        final base = _data(
          tasks: [
            _task('t1', title: '旧'),
            _task('t2', title: '远端旧'),
          ],
        );
        final local = _data(
          tasks: [
            _task('t1', title: '本地改', updatedAt: localTime),
            _task('t2', title: '远端旧'),
          ],
        );
        final remote = _data(
          tasks: [
            _task('t1', title: '旧'),
            _task('t2', title: '远端改', updatedAt: remoteTime),
          ],
        );

        final result = mergeSnapshots(base: base, local: local, remote: remote);
        final byId = {for (final task in result.data.tasks) task.id: task};
        expect(result.conflicts, 0);
        expect(byId['t1']!.title, '本地改');
        expect(byId['t2']!.title, '远端改');
      },
    );

    test('both sides make the same edit without conflict', () {
      final base = _data(tasks: [_task('t1', title: '旧')]);
      final same = _data(
        tasks: [_task('t1', title: '一致的新标题', updatedAt: localTime)],
      );
      final result = mergeSnapshots(base: base, local: same, remote: same);
      expect(result.conflicts, 0);
      expect(result.data.tasks.single.title, '一致的新标题');
    });

    test('concurrent edits keep the newer record and add a deterministic conflict copy', () {
      final base = _data(
        tasks: [_task('t1', title: '旧', updatedAt: baseTime)],
      );
      final local = _data(
        tasks: [_task('t1', title: '本地版本', updatedAt: localTime)],
      );
      final remote = _data(
        tasks: [_task('t1', title: '远端版本', updatedAt: remoteTime)],
      );

      final result = mergeSnapshots(base: base, local: local, remote: remote);
      expect(result.conflicts, 1);
      expect(result.data.tasks, hasLength(2));

      final winner = result.data.taskById('t1')!;
      expect(winner.title, '本地版本');
      expect(winner.updatedAt.toUtc(), localTime);

      final localMs = localTime.millisecondsSinceEpoch;
      final remoteMs = remoteTime.millisecondsSinceEpoch;
      final olderMs = remoteMs < localMs ? remoteMs : localMs;
      final newerMs = remoteMs < localMs ? localMs : remoteMs;
      final copyId = 't1__conflict__${olderMs}_$newerMs';
      final copy = result.data.taskById(copyId)!;
      expect(copy.title, '远端版本（冲突副本）');
      expect(copy.deletedAt, isNull);
      expect(copy.updatedAt.millisecondsSinceEpoch, localMs + 1);

      // Swapping sides converges to identical data (same copy id, same winner).
      final reversed = mergeSnapshots(base: base, local: remote, remote: local);
      expect(reversed.conflicts, 1);
      expect(
        jsonEncode(reversed.data.toJson()),
        jsonEncode(result.data.toJson()),
      );

      // Merging the already-merged snapshot with the same base is stable.
      final stable = mergeSnapshots(
        base: result.data,
        local: result.data,
        remote: result.data,
      );
      expect(stable.conflicts, 0);
      expect(_canonical(stable.data), _canonical(result.data));
    });

    test('equal timestamps use a deterministic winner in both directions', () {
      final base = _data(
        tasks: [_task('t1', title: '旧', updatedAt: baseTime)],
      );
      final a = _data(
        tasks: [_task('t1', title: '版本 A', updatedAt: localTime)],
      );
      final b = _data(
        tasks: [_task('t1', title: '版本 B', updatedAt: localTime)],
      );

      final ab = mergeSnapshots(base: base, local: a, remote: b);
      final ba = mergeSnapshots(base: base, local: b, remote: a);
      expect(ab.conflicts, 1);
      expect(ba.conflicts, 1);
      expect(jsonEncode(ab.data.toJson()), jsonEncode(ba.data.toJson()));
      expect(ab.data.tasks, hasLength(2));
    });

    test(
      'delete wins over a concurrent edit and never resurrects the record',
      () {
        final base = _data(
          tasks: [_task('t1', title: '旧', updatedAt: baseTime)],
        );
        final deleted = _data(
          tasks: [
            _task(
              't1',
              title: '旧',
              updatedAt: remoteTime,
              deletedAt: remoteTime,
            ),
          ],
        );
        final edited = _data(
          tasks: [_task('t1', title: '编辑后', updatedAt: localTime)],
        );

        final result = mergeSnapshots(
          base: base,
          local: edited,
          remote: deleted,
        );
        expect(result.data.tasks, hasLength(1));
        expect(result.data.tasks.single.deletedAt, isNotNull);
        expect(result.data.taskById('t1'), isNull);
        expect(result.data.taskById('t1', includeDeleted: true), isNotNull);

        // Even when the edited side is local, delete still wins.
        final reversed = mergeSnapshots(
          base: base,
          local: deleted,
          remote: edited,
        );
        expect(_canonical(reversed.data), _canonical(result.data));

        // Later merge against the tombstone does not bring the task back.
        final next = mergeSnapshots(
          base: result.data,
          local: edited,
          remote: result.data,
        );
        expect(next.data.taskById('t1'), isNull);
      },
    );

    test(
      'deleting one side while the other is unchanged removes the record',
      () {
        final base = _data(
          tasks: [_task('t1', title: '旧', updatedAt: baseTime)],
        );
        final deleted = _data(
          tasks: [
            _task('t1', title: '旧', updatedAt: localTime, deletedAt: localTime),
          ],
        );
        final result = mergeSnapshots(base: base, local: deleted, remote: base);
        expect(result.data.taskById('t1'), isNull);
        expect(result.data.tasks.single.deletedAt!.toUtc(), localTime);
      },
    );

    test('different records added on each side are unioned', () {
      final base = _data(tasks: const []);
      final local = _data(tasks: [_task('local', updatedAt: localTime)]);
      final remote = _data(tasks: [_task('remote', updatedAt: remoteTime)]);
      final result = mergeSnapshots(base: base, local: local, remote: remote);
      expect(result.conflicts, 0);
      expect(result.data.tasks.map((t) => t.id).toSet(), {'local', 'remote'});
    });

    test('conflicts apply to lists and memos with their own title field', () {
      final base = _data(
        lists: [_list('list', name: '旧清单', updatedAt: baseTime)],
        memos: [_memo('m1', title: '旧备忘', updatedAt: baseTime)],
      );
      final local = _data(
        lists: [_list('list', name: '本地清单', updatedAt: localTime)],
        memos: [_memo('m1', title: '本地备忘', updatedAt: localTime)],
      );
      final remote = _data(
        lists: [_list('list', name: '远端清单', updatedAt: remoteTime)],
        memos: [_memo('m1', title: '远端备忘', updatedAt: remoteTime)],
      );

      final result = mergeSnapshots(base: base, local: local, remote: remote);
      expect(result.conflicts, 2);
      expect(result.data.listById('list')!.name, '本地清单');
      expect(result.data.memoById('m1')!.title, '本地备忘');

      final listCopy = result.data.lists.firstWhere((l) => l.id != 'list');
      expect(listCopy.name, '远端清单（冲突副本）');
      final memoCopy = result.data.memos.firstWhere((m) => m.id != 'm1');
      expect(memoCopy.title, '远端备忘（冲突副本）');
    });

    test('conflict copy id avoids colliding with an existing record', () {
      final base = _data(
        tasks: [_task('t1', title: '旧', updatedAt: baseTime)],
      );
      final localMs = localTime.millisecondsSinceEpoch;
      final remoteMs = remoteTime.millisecondsSinceEpoch;
      final olderMs = remoteMs < localMs ? remoteMs : localMs;
      final newerMs = remoteMs < localMs ? localMs : remoteMs;
      final collisionId = 't1__conflict__${olderMs}_$newerMs';
      final local = _data(
        tasks: [
          _task('t1', title: '本地', updatedAt: localTime),
          _task(collisionId, title: '已有记录', updatedAt: baseTime),
        ],
      );
      final remote = _data(
        tasks: [_task('t1', title: '远端', updatedAt: remoteTime)],
      );
      final result = mergeSnapshots(base: base, local: local, remote: remote);
      expect(result.conflicts, 1);
      expect(result.data.tasks, hasLength(3));
      expect(result.data.taskById(collisionId)!.title, '已有记录');
      final copy = result.data.tasks.firstWhere(
        (t) => t.id == '${collisionId}_2',
      );
      expect(copy.title, '远端（冲突副本）');
    });
  });

  group('mergeImportedData', () {
    DateTime now() => DateTime.utc(2026, 2, 1, 12);

    test('adds new records, skips identical ones, and preserves local on id collisions', () {
      final local = _data(
        tasks: [
          _task('same', title: '相同任务'),
          _task('diff', title: '本地任务', updatedAt: DateTime.utc(2026, 1, 2)),
          _task('tomb', title: '已删除', deletedAt: DateTime.utc(2026, 1, 3)),
        ],
        memos: [_memo('m-same', title: '相同备忘')],
      );
      final incoming = AppData(
        lists: [_list('incoming-list', name: '导入清单')],
        tasks: [
          _task('same', title: '相同任务'),
          _task('diff', title: '导入任务'),
          _task('tomb', title: '要复活', updatedAt: DateTime.utc(2026, 1, 4)),
          _task('new', title: '新任务', listId: 'incoming-list'),
          _task(
            'deleted-incoming',
            title: '归档',
            deletedAt: DateTime.utc(2026, 1, 5),
          ),
        ],
        memos: [
          _memo('m-same', title: '相同备忘'),
          _memo('m-diff', title: '导入备忘'),
        ],
      );

      var counter = 0;
      final ids = ['copy-diff', 'copy-tomb', 'copy-memo'];
      final result = mergeImportedData(
        local: local,
        incoming: incoming,
        now: now(),
        newId: () => ids[counter++],
      );

      // added: incoming-list, new task, m-diff. skipped: same, deleted-incoming,
      // m-same. conflicts: diff task, tomb task, m-same? m-same is identical so none.
      expect(result.added, 3);
      expect(result.conflicts, 2);
      expect(result.skipped, 3);
      expect(result.data.listById('incoming-list')!.name, '导入清单');
      expect(result.data.taskById('same')!.title, '相同任务');
      expect(result.data.taskById('diff')!.title, '本地任务');
      expect(result.data.taskById('copy-diff')!.title, '导入任务（导入副本）');
      expect(result.data.taskById('copy-diff')!.updatedAt.toUtc(), now());
      expect(result.data.tasks.any((t) => t.id == 'deleted-incoming'), isFalse);
      expect(result.data.taskById('tomb'), isNull);
      expect(
        result.data.taskById('tomb', includeDeleted: true)!.deletedAt,
        isNotNull,
      );
      expect(result.data.taskById('copy-tomb')!.title, '要复活（导入副本）');
      expect(result.data.taskById('new')!.listId, 'incoming-list');
      expect(result.data.taskById('new')!.updatedAt.toUtc(), now());
      expect(result.data.memoById('m-same')!.title, '相同备忘');
      expect(result.data.memoById('m-diff')!.title, '导入备忘');
    });

    test('imported task whose list is missing goes to an active list', () {
      final local = _data(lists: [_list('local-list', name: '本地清单')]);
      final incoming = _data(
        lists: const [],
        tasks: [_task('t1', title: '孤儿任务', listId: 'does-not-exist')],
      );
      final result = mergeImportedData(
        local: local,
        incoming: incoming,
        now: now(),
        newId: () => 'unused',
      );
      expect(result.added, 1);
      expect(result.data.taskById('t1')!.listId, 'local-list');
    });

    test('creates a default inbox when importing a task into a completely empty profile', () {
      final local = _data(lists: const [], tasks: const []);
      final incoming = _data(
        lists: const [],
        tasks: [_task('t1', title: '孤儿任务', listId: 'missing')],
      );
      final result = mergeImportedData(
        local: local,
        incoming: incoming,
        now: now(),
        newId: () => 'new-inbox',
      );
      expect(result.added, 1);
      expect(result.data.activeLists.single.id, 'new-inbox');
      expect(result.data.activeLists.single.name, kDefaultInboxName);
      expect(result.data.taskById('t1')!.listId, 'new-inbox');
    });
  });
}
