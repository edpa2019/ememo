import 'package:ememo/core/storage/key_value_store.dart';
import 'package:ememo/domain/backup_codec.dart';
import 'package:ememo/domain/models/app_data.dart';
import 'package:ememo/domain/models/task.dart';
import 'package:ememo/domain/todo_rules.dart';
import 'package:ememo/state/app_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_support.dart';

void main() {
  test(
    'data and reminders are restored after a fresh controller initializes',
    () async {
      final store = MemoryKeyValueStore();
      final first = createTestController(
        store: store,
        now: DateTime(2026, 1, 5, 10),
      );
      await first.controller.initialize();

      final list = first.controller.createList('工作')!;
      first.controller.openTodo(TodoView.custom, listId: list.id);
      final task = first.controller.addTaskInCurrentView('带提醒的任务')!;
      first.controller.setTaskReminder(task.id, DateTime(2026, 1, 5, 18));
      final completed = first.controller.addTaskInCurrentView('已完成任务')!;
      first.controller.toggleTaskComplete(completed.id);
      final memo = first.controller.createMemo()!;
      first.controller.updateMemoTitle(memo.id, '长期资料');
      first.controller.updateMemoBody(memo.id, '需要跨设备记住的内容');
      first.controller.addMemoTag(memo.id, '资料');
      first.controller.linkTaskToMemo(memo.id, task.id);
      await first.controller.flush();

      // A new controller with the same store and a new clock simulates restart.
      final second = createTestController(
        store: store,
        now: DateTime(2026, 1, 5, 11),
      );
      await second.controller.initialize();

      expect(second.controller.data.activeLists.single.name, '工作');
      expect(second.controller.data.taskById(task.id)!.title, '带提醒的任务');
      expect(
        second.controller.data.taskById(task.id)!.reminderAt,
        DateTime(2026, 1, 5, 18),
      );
      expect(
        second.controller.data.taskById(completed.id)!.isCompleted,
        isTrue,
      );
      expect(second.controller.data.memoById(memo.id)!.title, '长期资料');
      expect(second.controller.data.memoById(memo.id)!.linkedTaskIds, [
        task.id,
      ]);

      // initialize() refreshes the OS schedule with pending reminders only.
      expect(second.reminders.latest.map((item) => item.id), [task.id]);
      expect(second.reminders.rescheduleCalls, 1);
    },
  );

  test(
    'corrupt local data is backed up under a recovery key and does not crash',
    () async {
      final store = MemoryKeyValueStore();
      await store.write(kAppDataKey, '{broken json');
      final f = createTestController(store: store);
      await f.controller.initialize();

      expect(f.controller.data.lists, isEmpty);
      expect(f.controller.loadWarning, contains('损坏'));
      expect(await store.read(kCorruptDataBackupKey), '{broken json');
    },
  );

  test('restore replaces data, persists immediately and marks remote force overwrite', () async {
    final f = createTestController(now: DateTime(2026, 1, 5, 10));
    final controller = f.controller;
    await controller.initialize();

    final list = controller.createList('工作')!;
    controller.openTodo(TodoView.custom, listId: list.id);
    final task = controller.addTaskInCurrentView('核心任务')!;
    controller.setTaskDueDate(task.id, DateTime(2026, 1, 6));
    controller.addTaskStep(task.id, '子步骤');
    controller.setTaskImportant(task.id, true);
    final completed = controller.addTaskInCurrentView('已完成任务')!;
    controller.toggleTaskComplete(completed.id);

    final memo = controller.createMemo()!;
    controller.updateMemoTitle(memo.id, '长期记忆');
    controller.updateMemoBody(memo.id, '## 资料\n- 关键结论');
    controller.setMemoCategory(memo.id, '工作');
    controller.addMemoTag(memo.id, '资料');
    controller.linkTaskToMemo(memo.id, task.id);
    await controller.flush();

    final backupJson = controller.buildBackupJson();
    final backup = BackupCodec.decode(backupJson);
    expect(backup.tasks, hasLength(2));
    expect(backup.memos.single.tags, ['资料']);

    // Add something that must disappear after restoring.
    controller.openTodo(TodoView.custom, listId: list.id);
    controller.addTaskInCurrentView('恢复后应消失');
    expect(controller.data.tasks.where((t) => !t.isDeleted), hasLength(3));

    await controller.restoreBackup(backup);

    expect(controller.data.tasks.where((t) => !t.isDeleted), hasLength(2));
    expect(controller.data.tasks.any((t) => t.title == '恢复后应消失'), isFalse);
    expect(controller.data.taskById(task.id)!.isImportant, isTrue);
    expect(controller.data.taskById(task.id)!.steps.single.title, '子步骤');
    expect(controller.data.memoById(memo.id)!.linkedTaskIds, [task.id]);
    expect(controller.data.listById(list.id)!.name, '工作');
    expect(controller.area, AppArea.todo);
    expect(controller.todoView, TodoView.myDay);
    expect(controller.selectedTaskId, isNull);
    expect(controller.selectedMemoId, isNull);
    expect(controller.selectedListId, isNull);
    expect(await f.store.read(kPendingForceOverwriteKey), '1');
    final persisted = await f.store.read(kAppDataKey);
    expect(persisted, contains('核心任务'));
    expect(persisted, isNot(contains('恢复后应消失')));
  });

  test('import merges new records and keeps existing ones', () async {
    final f = createTestController(now: DateTime(2026, 1, 5, 10));
    final controller = f.controller;
    await controller.initialize();

    final list = controller.createList('工作')!;
    controller.openTodo(TodoView.custom, listId: list.id);
    controller.addTaskInCurrentView('已有任务');
    final backupData = AppData.fromJson(controller.data.toJson());

    final importedTask = TaskModel(
      id: 'imported-task',
      listId: list.id,
      title: '导入的新任务',
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );
    final incoming = backupData.copyWith(
      tasks: <TaskModel>[...backupData.tasks, importedTask],
    );

    final result = controller.importBackup(incoming);
    expect(result.added, 1);
    expect(result.conflicts, 0);
    expect(result.skipped, 2); // identical list and task
    expect(controller.data.tasks, hasLength(2));
    expect(controller.data.taskById('imported-task')!.title, '导入的新任务');
    expect(controller.data.activeLists.single.name, '工作');
  });
}
