import 'package:ememo/domain/date_values.dart';
import 'package:ememo/domain/models/app_data.dart';
import 'package:ememo/domain/models/recurrence.dart';
import 'package:ememo/domain/todo_rules.dart';
import 'package:ememo/state/app_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_support.dart';

void main() {
  test(
    'adding tasks applies the flags and default list of the current view',
    () async {
      final f = createTestController(now: DateTime(2026, 1, 5, 10));
      final controller = f.controller;
      await controller.initialize();

      expect(controller.data.lists, isEmpty);
      expect(controller.todoView, TodoView.myDay);

      final first = controller.addTaskInCurrentView('  写周报  ')!;
      expect(first.title, '写周报');
      expect(first.inMyDay, isTrue);
      expect(first.myDayAddedAt, DateTime(2026, 1, 5, 10));
      expect(first.isImportant, isFalse);
      expect(controller.data.activeLists.single.name, kDefaultInboxName);
      final inbox = controller.data.activeLists.single;
      expect(first.listId, inbox.id);

      final second = controller.addTaskInCurrentView('第二项')!;
      expect(second.listId, inbox.id);
      expect(second.myDaySortOrder, lessThan(first.myDaySortOrder));
      expect(
        activeTasksForView(
          controller.data,
          view: TodoView.myDay,
          clock: f.clock.value,
        ).map((task) => task.id),
        [second.id, first.id],
      );
      expect(controller.addTaskInCurrentView('   '), isNull);

      controller.openTodo(TodoView.important);
      final important = controller.addTaskInCurrentView('重要事项')!;
      expect(important.isImportant, isTrue);
      expect(important.inMyDay, isFalse);
      expect(important.listId, inbox.id);
      expect(important.dueDate, isNull);

      controller.openTodo(TodoView.planned);
      final planned = controller.addTaskInCurrentView('今日计划')!;
      expect(planned.dueDate, dateOnly(DateTime(2026, 1, 5)));
      expect(planned.isImportant, isFalse);
      expect(planned.inMyDay, isFalse);

      controller.openTodo(TodoView.all);
      final plain = controller.addTaskInCurrentView('普通任务')!;
      expect(plain.isImportant, isFalse);
      expect(plain.inMyDay, isFalse);
      expect(plain.dueDate, isNull);
      expect(plain.listId, inbox.id);

      final work = controller.createList(' 工作 ')!;
      expect(work.name, '工作');
      expect(work.colorValue, isNot(inbox.colorValue));
      controller.openTodo(TodoView.custom, listId: work.id);
      final workTask = controller.addTaskInCurrentView('工作项')!;
      expect(workTask.listId, work.id);
      expect(workTask.inMyDay, isFalse);
      expect(workTask.sortOrder, 0);

      controller.renameList(work.id, '项目');
      expect(controller.data.listById(work.id)!.name, '项目');
      controller.renameList(work.id, '   ');
      expect(controller.data.listById(work.id)!.name, '项目');
    },
  );

  test('recurring task generates the next occurrence once and My Day rolls over', () async {
    final f = createTestController(now: DateTime(2026, 1, 5, 9));
    final controller = f.controller;
    await controller.initialize();

    final original = controller.addTaskInCurrentView('周会')!;
    controller.addTaskStep(original.id, '准备议程');
    final stepId = controller.data.taskById(original.id)!.steps.single.id;
    controller.toggleTaskStep(original.id, stepId);
    expect(controller.data.taskById(original.id)!.completedStepCount, 1);

    controller.setTaskDueDate(original.id, DateTime(2026, 1, 5));
    controller.setTaskReminder(original.id, DateTime(2026, 1, 5, 18));
    controller.setTaskRecurrence(
      original.id,
      const RecurrenceRule(frequency: RecurrenceFrequency.weekly),
    );
    final before = controller.data.taskById(original.id)!;
    expect(before.recurrence?.label, '每周');
    expect(before.reminderAt, DateTime(2026, 1, 5, 18));

    // Complete overdue on Wednesday; next weekly occurrence is the next Monday.
    f.clock.value = DateTime(2026, 1, 7, 10);
    controller.toggleTaskComplete(original.id);
    final completed = controller.data.taskById(original.id)!;
    expect(completed.isCompleted, isTrue);
    expect(completed.completedAt, DateTime(2026, 1, 7, 10));
    expect(completed.spawnedNextTaskId, isNotNull);
    expect(controller.data.tasks, hasLength(2));

    final next = controller.data.taskById(completed.spawnedNextTaskId)!;
    expect(next.title, '周会');
    expect(next.listId, original.listId);
    expect(next.dueDate, DateTime(2026, 1, 12));
    expect(next.reminderAt, DateTime(2026, 1, 12, 18));
    expect(next.steps.single.title, '准备议程');
    expect(next.steps.single.isCompleted, isFalse);
    expect(next.steps.single.id, isNot(before.steps.single.id));
    expect(next.isCompleted, isFalse);
    expect(next.inMyDay, isFalse);
    expect(next.seriesId, original.id);
    expect(next.recurrence, before.recurrence);

    final myDayActive = activeTasksForView(
      controller.data,
      view: TodoView.myDay,
      clock: f.clock.value,
    );
    expect(myDayActive.map((task) => task.id), isNot(contains(original.id)));
    final myDayCompleted = completedTasksForView(
      controller.data,
      view: TodoView.myDay,
      clock: f.clock.value,
    );
    expect(myDayCompleted.map((task) => task.id), contains(original.id));

    // Un-completing and completing the original again must not duplicate the next.
    controller.toggleTaskComplete(original.id);
    expect(controller.data.taskById(original.id)!.isCompleted, isFalse);
    expect(controller.data.taskById(original.id)!.completedAt, isNull);
    expect(controller.data.taskById(original.id)!.spawnedNextTaskId, next.id);

    f.clock.value = DateTime(2026, 1, 8, 9);
    controller.toggleTaskComplete(original.id);
    expect(controller.data.tasks, hasLength(2));
    expect(controller.data.taskById(original.id)!.spawnedNextTaskId, next.id);

    // Completing the second occurrence creates the third.
    f.clock.value = DateTime(2026, 1, 12, 9, 30);
    controller.toggleTaskComplete(next.id);
    expect(controller.data.tasks, hasLength(3));
    final second = controller.data.taskById(next.id)!;
    final third = controller.data.taskById(second.spawnedNextTaskId)!;
    expect(third.dueDate, DateTime(2026, 1, 19));
    expect(third.reminderAt, DateTime(2026, 1, 19, 18));
    expect(third.seriesId, original.id);
    expect(third.steps.single.isCompleted, isFalse);

    // My Day carries unfinished items across days, but clears old completed ones.
    final carry = controller.addTaskInCurrentView('持续任务')!;
    expect(carry.inMyDay, isTrue);
    f.clock.value = DateTime(2026, 1, 13, 0, 5);
    await controller.handleAppResumed();

    final originalAfter = controller.data.taskById(original.id)!;
    expect(originalAfter.inMyDay, isFalse);
    expect(originalAfter.myDayAddedAt, isNull);
    expect(originalAfter.updatedAt, DateTime(2026, 1, 13, 0, 5));
    expect(controller.data.taskById(carry.id)!.inMyDay, isTrue);
    expect(controller.data.taskById(third.id)!.inMyDay, isFalse);
    expect(
      activeTasksForView(
        controller.data,
        view: TodoView.myDay,
        clock: f.clock.value,
      ).map((task) => task.id),
      [carry.id],
    );
  });

  test('recurrence stops when the end date would be exceeded', () async {
    final f = createTestController(now: DateTime(2026, 1, 5, 10));
    final controller = f.controller;
    await controller.initialize();
    final list = controller.createList('站会')!;
    controller.openTodo(TodoView.custom, listId: list.id);
    final first = controller.addTaskInCurrentView('每日站会')!;
    controller.setTaskDueDate(first.id, DateTime(2026, 1, 5));
    controller.setTaskRecurrence(
      first.id,
      RecurrenceRule(
        frequency: RecurrenceFrequency.daily,
        endDate: DateTime(2026, 1, 6),
      ),
    );

    controller.toggleTaskComplete(first.id);
    final firstDone = controller.data.taskById(first.id)!;
    final second = controller.data.taskById(firstDone.spawnedNextTaskId)!;
    expect(second.dueDate, DateTime(2026, 1, 6));

    f.clock.value = DateTime(2026, 1, 6, 10);
    controller.toggleTaskComplete(second.id);
    final secondDone = controller.data.taskById(second.id)!;
    expect(secondDone.isCompleted, isTrue);
    expect(secondDone.spawnedNextTaskId, isNull);
    expect(controller.data.tasks, hasLength(2));
  });

  test('setTaskRecurrence ensures a due date and clearing due date drops recurrence', () async {
    final f = createTestController(now: DateTime(2026, 1, 5, 10));
    final controller = f.controller;
    await controller.initialize();
    final task = controller.addTaskInCurrentView('订阅续费')!;
    expect(task.dueDate, isNull);

    controller.setTaskRecurrence(
      task.id,
      const RecurrenceRule(frequency: RecurrenceFrequency.monthly, interval: 3),
    );
    var updated = controller.data.taskById(task.id)!;
    expect(updated.dueDate, dateOnly(DateTime(2026, 1, 5)));
    expect(updated.recurrence!.label, '每 3 个月');

    controller.setTaskDueDate(task.id, null);
    updated = controller.data.taskById(task.id)!;
    expect(updated.dueDate, isNull);
    expect(updated.recurrence, isNull);
  });

  test('reordering works for custom lists and My Day using adjusted indices', () async {
    final f = createTestController(now: DateTime(2026, 1, 5, 10));
    final controller = f.controller;
    await controller.initialize();

    final list = controller.createList('排序')!;
    controller.openTodo(TodoView.custom, listId: list.id);
    final a = controller.addTaskInCurrentView('A')!;
    final b = controller.addTaskInCurrentView('B')!;
    final c = controller.addTaskInCurrentView('C')!;

    List<String> ids() => activeTasksForView(
      controller.data,
      view: TodoView.custom,
      listId: list.id,
      clock: f.clock.value,
    ).map((task) => task.id).toList();

    expect(ids(), [c.id, b.id, a.id]);

    // Move C (index 0) to the end (index 2, already adjusted by onReorderItem).
    controller.reorderTasks(
      view: TodoView.custom,
      listId: list.id,
      oldIndex: 0,
      newIndex: 2,
    );
    expect(ids(), [b.id, a.id, c.id]);
    expect(
      {for (final id in ids()) controller.data.taskById(id)!.sortOrder},
      {0.0, 1.0, 2.0},
    );

    controller.reorderTasks(
      view: TodoView.custom,
      listId: list.id,
      oldIndex: 2,
      newIndex: 0,
    );
    expect(ids(), [c.id, b.id, a.id]);

    // No-op reorder does not change anything.
    final before = controller.data.tasks.map((task) => task.updatedAt).toList();
    controller.reorderTasks(
      view: TodoView.custom,
      listId: list.id,
      oldIndex: 1,
      newIndex: 1,
    );
    expect(
      controller.data.tasks.map((task) => task.updatedAt).toList(),
      before,
    );

    // Reordering is a no-op for derived smart lists.
    controller.reorderTasks(view: TodoView.important, oldIndex: 0, newIndex: 1);

    controller.openTodo(TodoView.myDay);
    final m1 = controller.addTaskInCurrentView('M1')!;
    final m2 = controller.addTaskInCurrentView('M2')!;
    final m3 = controller.addTaskInCurrentView('M3')!;
    List<String> myDayIds() => activeTasksForView(
      controller.data,
      view: TodoView.myDay,
      clock: f.clock.value,
    ).map((task) => task.id).toList();
    expect(myDayIds(), [m3.id, m2.id, m1.id]);

    controller.reorderTasks(view: TodoView.myDay, oldIndex: 0, newIndex: 1);
    expect(myDayIds(), [m2.id, m3.id, m1.id]);
    expect(
      myDayIds()
          .map((id) => controller.data.taskById(id)!.myDaySortOrder)
          .toList(),
      [0.0, 1.0, 2.0],
    );
  });

  test(
    'moving tasks, toggling My Day and batch operations commit consistently',
    () async {
      final f = createTestController(now: DateTime(2026, 1, 5, 10));
      final controller = f.controller;
      await controller.initialize();

      final source = controller.createList('来源')!;
      final target = controller.createList('目标')!;
      controller.openTodo(TodoView.custom, listId: source.id);
      final a = controller.addTaskInCurrentView('A')!;
      final b = controller.addTaskInCurrentView('B')!;
      final c = controller.addTaskInCurrentView('C')!;
      final d = controller.addTaskInCurrentView('D')!;

      expect(controller.batchSetImportant([a.id, b.id, c.id], true), 3);
      expect(controller.data.taskById(a.id)!.isImportant, isTrue);
      expect(controller.batchSetImportant([a.id], true), 0);

      expect(controller.batchMove([a.id, b.id, c.id], target.id), 3);
      final targetOrder = activeTasksForView(
        controller.data,
        view: TodoView.custom,
        listId: target.id,
        clock: f.clock.value,
      );
      expect(targetOrder.map((task) => task.id), [a.id, b.id, c.id]);
      expect(
        activeTasksForView(
          controller.data,
          view: TodoView.custom,
          listId: source.id,
        ).map((task) => task.id),
        [d.id],
      );

      expect(controller.batchMove([a.id], target.id), 0);

      // My Day membership is independent from the owning list.
      controller.addTaskToMyDay(a.id);
      expect(controller.data.taskById(a.id)!.inMyDay, isTrue);
      controller.removeTaskFromMyDay(a.id);
      expect(controller.data.taskById(a.id)!.inMyDay, isFalse);

      expect(controller.batchComplete([a.id, b.id, c.id, d.id]), 4);
      final completedTarget = completedTasksForView(
        controller.data,
        view: TodoView.custom,
        listId: target.id,
        clock: f.clock.value,
      );
      expect(completedTarget.map((task) => task.id).toSet(), {
        a.id,
        b.id,
        c.id,
      });
      expect(
        activeTasksForView(
          controller.data,
          view: TodoView.custom,
          listId: source.id,
        ),
        isEmpty,
      );

      // Completing an already completed task as part of a batch is skipped.
      expect(controller.batchComplete([a.id, d.id]), 0);

      expect(controller.batchDelete([c.id, d.id, 'missing-id']), 2);
      expect(controller.data.taskById(c.id), isNull);
      expect(controller.data.taskById(d.id), isNull);
      expect(
        controller.data.tasks.where((task) => !task.isDeleted),
        hasLength(2),
      );
      expect(controller.batchDelete(const []), 0);
    },
  );

  test(
    'deleting tasks and lists tombstones children and cleans memo links',
    () async {
      final f = createTestController(now: DateTime(2026, 1, 5, 10));
      final controller = f.controller;
      await controller.initialize();

      final list = controller.createList('工作')!;
      controller.openTodo(TodoView.custom, listId: list.id);
      final t1 = controller.addTaskInCurrentView('任务一')!;
      final t2 = controller.addTaskInCurrentView('任务二')!;

      controller.createMemo();
      final memo = controller.selectedMemo!;
      controller.updateMemoTitle(memo.id, '背景资料');
      controller.linkTaskToMemo(memo.id, t1.id);
      controller.linkTaskToMemo(memo.id, t2.id);
      controller.linkTaskToMemo(memo.id, t2.id); // duplicate is ignored
      expect(controller.memosForTask(t1.id).map((m) => m.id), [memo.id]);
      expect(
        controller.tasksForMemo(controller.data.memoById(memo.id)!).length,
        2,
      );

      controller.openTodo(TodoView.custom, listId: list.id);
      controller.selectTask(t1.id);
      expect(controller.selectedTaskId, t1.id);
      controller.deleteTask(t1.id);
      expect(controller.data.taskById(t1.id), isNull);
      expect(
        controller.data.taskById(t1.id, includeDeleted: true)!.deletedAt,
        isNotNull,
      );
      expect(controller.selectedTaskId, isNull);
      expect(controller.data.memoById(memo.id)!.linkedTaskIds, [t2.id]);
      expect(controller.memosForTask(t1.id), isEmpty);

      controller.selectTask(t2.id);
      controller.deleteList(list.id);
      expect(controller.data.listById(list.id), isNull);
      expect(
        controller.data.listById(list.id, includeDeleted: true)!.deletedAt,
        isNotNull,
      );
      expect(controller.data.taskById(t2.id), isNull);
      expect(controller.data.taskById(t2.id, includeDeleted: true), isNotNull);
      expect(controller.data.memoById(memo.id)!.linkedTaskIds, isEmpty);
      expect(controller.selectedTaskId, isNull);
      expect(controller.todoView, TodoView.myDay);
      expect(controller.selectedListId, isNull);

      // Steps can be added, toggled and removed.
      final another = controller.addTaskInCurrentView('带步骤的任务')!;
      controller.addTaskStep(another.id, '第一步');
      final step = controller.data.taskById(another.id)!.steps.single;
      controller.toggleTaskStep(another.id, step.id);
      expect(
        controller.data.taskById(another.id)!.steps.single.isCompleted,
        isTrue,
      );
      controller.removeTaskStep(another.id, step.id);
      expect(controller.data.taskById(another.id)!.steps, isEmpty);
    },
  );

  test(
    'memo create, edit, tags, category, pin, archive, search and linking',
    () async {
      final f = createTestController(now: DateTime(2026, 1, 6, 10));
      final controller = f.controller;
      await controller.initialize();

      final created = controller.createMemo()!;
      expect(controller.area, AppArea.memo);
      expect(controller.memoFilter, MemoFilter.all);
      expect(controller.selectedMemoId, created.id);
      expect(created.title, isEmpty);

      controller.updateMemoTitle(created.id, '项目长期记忆');
      controller.updateMemoBody(created.id, '# 背景\n项目代号 Alpha，关键结论是保持本地优先。');
      controller.setMemoCategory(created.id, '  工作  ');
      controller.addMemoTag(created.id, '资料');
      controller.addMemoTag(created.id, '资料'); // duplicate
      controller.addMemoTag(created.id, 'Alpha');
      controller.addMemoTag(created.id, 'alpha'); // case-insensitive duplicate
      controller.addMemoTag(created.id, '  灵感  ');
      expect(controller.data.memoById(created.id)!.category, '工作');
      expect(controller.data.memoById(created.id)!.tags, ['资料', 'Alpha', '灵感']);
      expect(controller.allMemoTags, ['Alpha', '灵感', '资料']);
      expect(controller.allMemoCategories, ['工作']);

      controller.removeMemoTag(created.id, 'Alpha');
      expect(controller.data.memoById(created.id)!.tags, ['资料', '灵感']);

      var visible = controller.visibleMemos(filter: MemoFilter.all);
      expect(visible.map((memo) => memo.id), [created.id]);
      visible = controller.visibleMemos(query: 'alpha');
      expect(visible, hasLength(1));
      visible = controller.visibleMemos(query: '不存在');
      expect(visible, isEmpty);
      visible = controller.visibleMemos(tag: '资料');
      expect(visible, hasLength(1));
      visible = controller.visibleMemos(tag: '其他');
      expect(visible, isEmpty);
      visible = controller.visibleMemos(category: '工作');
      expect(visible, hasLength(1));
      visible = controller.visibleMemos(category: '生活');
      expect(visible, isEmpty);

      controller.toggleMemoPinned(created.id);
      expect(controller.visibleMemos(filter: MemoFilter.pinned), hasLength(1));
      controller.toggleMemoArchived(created.id);
      expect(controller.visibleMemos(filter: MemoFilter.all), isEmpty);
      expect(controller.visibleMemos(filter: MemoFilter.pinned), isEmpty);
      expect(
        controller.visibleMemos(filter: MemoFilter.archived),
        hasLength(1),
      );
      controller.toggleMemoArchived(created.id);
      controller.toggleMemoPinned(created.id);
      expect(controller.visibleMemos(filter: MemoFilter.pinned), isEmpty);
      expect(controller.visibleMemos(filter: MemoFilter.all), hasLength(1));

      final task = controller.addTaskInCurrentView('关联任务')!;
      controller.openMemoById(created.id);
      expect(controller.selectedMemoId, created.id);
      controller.linkTaskToMemo(created.id, task.id);
      expect(
        controller.tasksForMemo(controller.data.memoById(created.id)!),
        hasLength(1),
      );
      expect(controller.memosForTask(task.id).single.id, created.id);
      controller.unlinkTaskFromMemo(created.id, task.id);
      expect(controller.data.memoById(created.id)!.linkedTaskIds, isEmpty);

      controller.deleteMemo(created.id);
      expect(controller.data.memoById(created.id), isNull);
      expect(
        controller.data.memoById(created.id, includeDeleted: true),
        isNotNull,
      );
      expect(controller.selectedMemoId, isNull);
      expect(controller.allMemoTags, isEmpty);
      expect(controller.visibleMemos(filter: MemoFilter.all), isEmpty);

      // Opening a tombstoned memo does nothing.
      controller.openMemoById(created.id);
      expect(controller.selectedMemoId, isNull);
    },
  );

  test('memo list ordering places pinned first and then most recently updated', () async {
    final f = createTestController(now: DateTime(2026, 1, 6, 10));
    final controller = f.controller;
    await controller.initialize();

    final first = controller.createMemo()!;
    controller.updateMemoTitle(first.id, '第一条');
    f.clock.value = DateTime(2026, 1, 6, 11);
    final second = controller.createMemo()!;
    controller.updateMemoTitle(second.id, '第二条');
    controller.updateMemoBody(second.id, '最近更新');

    expect(controller.visibleMemos().map((m) => m.id), [second.id, first.id]);

    controller.toggleMemoPinned(first.id);
    expect(controller.visibleMemos().map((m) => m.id), [first.id, second.id]);

    f.clock.value = DateTime(2026, 1, 6, 12);
    controller.updateMemoBody(first.id, '更新置顶项');
    controller.toggleMemoArchived(first.id);
    // Archiving a pinned memo hides it from pinned/all, but not from archived.
    expect(controller.visibleMemos().map((m) => m.id), [second.id]);
    expect(
      controller.visibleMemos(filter: MemoFilter.archived).map((m) => m.id),
      [first.id],
    );
  });
}
