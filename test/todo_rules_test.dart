import 'package:ememo/domain/date_values.dart';
import 'package:ememo/domain/models/app_data.dart';
import 'package:ememo/domain/models/recurrence.dart';
import 'package:ememo/domain/models/task.dart';
import 'package:ememo/domain/models/task_list.dart';
import 'package:ememo/domain/models/task_step.dart';
import 'package:ememo/domain/todo_rules.dart';
import 'package:flutter_test/flutter_test.dart';

TaskListModel _list(String id, {String name = '清单'}) => TaskListModel(
  id: id,
  name: name,
  colorValue: 0xFF2564CF,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
);

TaskModel _task(
  String id, {
  String listId = 'list',
  String title = '任务',
  DateTime? dueDate,
  DateTime? reminderAt,
  bool important = false,
  bool completed = false,
  bool inMyDay = false,
  double sortOrder = 0,
  double myDaySortOrder = 0,
  List<TaskStepModel> steps = const [],
  RecurrenceRule? recurrence,
  DateTime? completedAt,
  DateTime? deletedAt,
  String? spawnedNextTaskId,
}) {
  final created = DateTime(2026, 1, 1, 9);
  return TaskModel(
    id: id,
    listId: listId,
    title: title,
    dueDate: dueDate,
    reminderAt: reminderAt,
    isImportant: important,
    isCompleted: completed,
    completedAt: completedAt,
    steps: steps,
    recurrence: recurrence,
    createdAt: created,
    updatedAt: completedAt ?? created,
    deletedAt: deletedAt,
    inMyDay: inMyDay,
    myDayAddedAt: inMyDay ? created : null,
    sortOrder: sortOrder,
    myDaySortOrder: myDaySortOrder,
    spawnedNextTaskId: spawnedNextTaskId,
  );
}

void main() {
  group('view selectors', () {
    final listA = _list('list', name: '任务');
    final listB = _list('other', name: '工作');
    final now = DateTime(2026, 1, 10, 12);

    final tasks = <TaskModel>[
      _task('a', title: '我的一天 A', inMyDay: true, myDaySortOrder: 2),
      _task('b', title: '我的一天 B', inMyDay: true, myDaySortOrder: 1),
      _task('c', title: '重要', important: true),
      _task('d', title: '已计划', dueDate: DateTime(2026, 1, 12)),
      _task('e', title: '清单二', listId: 'other'),
      _task('f', title: '已完成', completed: true, completedAt: now),
      _task('g', title: '已删除', deletedAt: now),
      _task('h', title: '无主清单', listId: 'missing'),
    ];
    final data = AppData(lists: [listA, listB], tasks: tasks);

    test('My Day keeps manual order and only includes live tasks', () {
      final result = activeTasksForView(data, view: TodoView.myDay, clock: now);
      expect(result.map((t) => t.id), ['b', 'a']);
    });

    test('Important, Planned, All and custom selectors work', () {
      expect(
        activeTasksForView(
          data,
          view: TodoView.important,
          clock: now,
        ).map((t) => t.id),
        ['c'],
      );
      final planned = activeTasksForView(
        data,
        view: TodoView.planned,
        clock: now,
      );
      expect(planned.map((t) => t.id), ['d']);
      final all = activeTasksForView(data, view: TodoView.all, clock: now);
      expect(all.map((t) => t.id).toSet(), {'a', 'b', 'c', 'd', 'e'});
      final custom = activeTasksForView(
        data,
        view: TodoView.custom,
        listId: 'other',
        clock: now,
      );
      expect(custom.map((t) => t.id), ['e']);
    });

    test('completed tasks are returned separately and respect filters', () {
      final completed = completedTasksForView(
        data,
        view: TodoView.all,
        clock: now,
      );
      expect(completed.map((t) => t.id), ['f']);
      final inMyDay = _task(
        'm',
        inMyDay: true,
        completed: true,
        completedAt: DateTime(2026, 1, 10, 8),
      );
      final oldMyDay = _task(
        'old',
        inMyDay: true,
        completed: true,
        completedAt: DateTime(2026, 1, 9, 23),
      );
      final withMyDay = AppData(lists: [listA], tasks: [inMyDay, oldMyDay]);
      expect(
        completedTasksForView(
          withMyDay,
          view: TodoView.myDay,
          clock: now,
        ).map((t) => t.id),
        ['m'],
      );
    });
  });

  group('My Day rollover', () {
    test(
      'unfinished stays, old completed is removed, today completed stays',
      () {
        final today = DateTime(2026, 1, 10, 0, 0, 5);
        final data = AppData(
          lists: [_list('list')],
          tasks: [
            _task('open', inMyDay: true, myDaySortOrder: 1),
            _task(
              'doneOld',
              inMyDay: true,
              completed: true,
              completedAt: DateTime(2026, 1, 9, 20),
            ),
            _task(
              'doneToday',
              inMyDay: true,
              completed: true,
              completedAt: DateTime(2026, 1, 10, 0, 0, 1),
            ),
            _task(
              'notMine',
              completed: true,
              completedAt: DateTime(2026, 1, 9, 20),
            ),
          ],
        );

        final rolled = applyMyDayRollover(data, clock: today);
        final byId = {for (final task in rolled.tasks) task.id: task};
        expect(byId['open']!.inMyDay, isTrue);
        expect(byId['doneOld']!.inMyDay, isFalse);
        expect(byId['doneOld']!.myDayAddedAt, isNull);
        expect(byId['doneOld']!.updatedAt, DateTime(2026, 1, 10, 0, 0, 5));
        expect(byId['doneToday']!.inMyDay, isTrue);
        expect(byId['notMine']!.inMyDay, isFalse);
        expect(identical(rolled, data), isFalse);
      },
    );

    test('returns the same instance when nothing changes', () {
      final data = AppData(
        lists: [_list('list')],
        tasks: [_task('open', inMyDay: true)],
      );
      expect(
        identical(applyMyDayRollover(data, clock: DateTime(2026, 2, 1)), data),
        isTrue,
      );
    });
  });

  group('nextOccurrenceDate', () {
    DateTime day(int y, int m, int d, [int h = 9]) => DateTime(y, m, d, h);

    test('daily completed on time moves to next day', () {
      const rule = RecurrenceRule(frequency: RecurrenceFrequency.daily);
      expect(
        nextOccurrenceDate(
          rule: rule,
          dueDate: day(2026, 1, 5),
          completedAt: day(2026, 1, 5),
        ),
        day(2026, 1, 6, 0),
      );
    });

    test('overdue daily task skips missed days instead of creating another overdue task', () {
      const rule = RecurrenceRule(frequency: RecurrenceFrequency.daily);
      expect(
        nextOccurrenceDate(
          rule: rule,
          dueDate: day(2026, 1, 5),
          completedAt: day(2026, 1, 10),
        ),
        day(2026, 1, 11, 0),
      );
      expect(
        nextOccurrenceDate(
          rule: const RecurrenceRule(
            frequency: RecurrenceFrequency.daily,
            interval: 3,
          ),
          dueDate: day(2026, 1, 5),
          completedAt: day(2026, 1, 10),
        ),
        day(2026, 1, 11, 0),
      );
    });

    test('weekly Monday task completed on Wednesday moves to next Monday', () {
      const rule = RecurrenceRule(frequency: RecurrenceFrequency.weekly);
      // 2026-01-05 is a Monday.
      expect(
        nextOccurrenceDate(
          rule: rule,
          dueDate: day(2026, 1, 5),
          completedAt: day(2026, 1, 7),
        ),
        day(2026, 1, 12, 0),
      );
    });

    test('early completion still schedules the next cadence', () {
      const rule = RecurrenceRule(frequency: RecurrenceFrequency.weekly);
      expect(
        nextOccurrenceDate(
          rule: rule,
          dueDate: day(2026, 1, 12),
          completedAt: day(2026, 1, 5),
        ),
        day(2026, 1, 19, 0),
      );
    });

    test('monthly recurrence clamps to shorter months and returns to the anchor day', () {
      const rule = RecurrenceRule(frequency: RecurrenceFrequency.monthly);
      final first = nextOccurrenceDate(
        rule: rule,
        dueDate: day(2026, 1, 31),
        completedAt: day(2026, 1, 31),
      );
      expect(first, day(2026, 2, 28, 0));
      final second = nextOccurrenceDate(
        rule: rule,
        dueDate: day(2026, 1, 31),
        completedAt: day(2026, 2, 28),
      );
      expect(second, day(2026, 3, 31, 0));
    });

    test('yearly recurrence handles leap day', () {
      const rule = RecurrenceRule(frequency: RecurrenceFrequency.yearly);
      expect(
        nextOccurrenceDate(
          rule: rule,
          dueDate: day(2024, 2, 29),
          completedAt: day(2024, 2, 29),
        ),
        day(2025, 2, 28, 0),
      );
      expect(
        nextOccurrenceDate(
          rule: rule,
          dueDate: day(2024, 2, 29),
          completedAt: day(2025, 2, 28),
        ),
        day(2026, 2, 28, 0),
      );
    });

    test('end date is inclusive and stops later occurrences', () {
      final rule = RecurrenceRule(
        frequency: RecurrenceFrequency.weekly,
        endDate: DateTime(2026, 1, 12),
      );
      expect(
        nextOccurrenceDate(
          rule: rule,
          dueDate: day(2026, 1, 5),
          completedAt: day(2026, 1, 5),
        ),
        day(2026, 1, 12, 0),
      );
      expect(
        nextOccurrenceDate(
          rule: rule,
          dueDate: day(2026, 1, 5),
          completedAt: day(2026, 1, 12),
        ),
        isNull,
      );
    });
  });

  group('buildNextOccurrence', () {
    test('clones content, resets steps, clears My Day and shifts reminder', () {
      final previous = _task(
        'orig',
        title: '周会',
        dueDate: DateTime(2026, 1, 5),
        reminderAt: DateTime(2026, 1, 4, 20, 30),
        important: true,
        inMyDay: true,
        sortOrder: 3.5,
        steps: [
          TaskStepModel(id: 's1', title: '准备议程', isCompleted: true),
          TaskStepModel(id: 's2', title: '发纪要'),
        ],
        recurrence: const RecurrenceRule(frequency: RecurrenceFrequency.weekly),
      );

      var stepCounter = 0;
      final next = buildNextOccurrence(
        previous: previous,
        newTaskId: 'next',
        newStepId: () => 'new-step-${stepCounter++}',
        nextDueDate: DateTime(2026, 1, 12),
        now: DateTime(2026, 1, 7, 15),
      );

      expect(next.id, 'next');
      expect(next.title, '周会');
      expect(next.listId, previous.listId);
      expect(next.isImportant, isTrue);
      expect(next.isCompleted, isFalse);
      expect(next.completedAt, isNull);
      expect(next.inMyDay, isFalse);
      expect(next.myDayAddedAt, isNull);
      expect(next.sortOrder, 3.5);
      expect(next.dueDate, DateTime(2026, 1, 12));
      expect(next.reminderAt, DateTime(2026, 1, 11, 20, 30));
      expect(next.seriesId, 'orig');
      expect(next.recurrence, previous.recurrence);
      expect(next.steps.map((step) => step.title), ['准备议程', '发纪要']);
      expect(next.steps.every((step) => !step.isCompleted), isTrue);
      expect(next.steps.map((step) => step.id), ['new-step-0', 'new-step-1']);
    });

    test('reminder on the due date keeps its time when moved', () {
      final previous = _task(
        'orig',
        dueDate: DateTime(2026, 1, 5),
        reminderAt: DateTime(2026, 1, 5, 9, 15),
        recurrence: const RecurrenceRule(frequency: RecurrenceFrequency.daily),
      );
      final next = buildNextOccurrence(
        previous: previous,
        newTaskId: 'next',
        newStepId: () => 's',
        nextDueDate: DateTime(2026, 1, 6),
        now: DateTime(2026, 1, 5, 10),
      );
      expect(next.reminderAt, DateTime(2026, 1, 6, 9, 15));
    });
  });

  test('isSameCalendarDay and isTaskOverdue behave as expected', () {
    expect(
      isSameCalendarDay(DateTime(2026, 1, 5, 23), DateTime(2026, 1, 5, 0)),
      isTrue,
    );
    final overdue = _task('a', dueDate: DateTime(2026, 1, 4));
    expect(isTaskOverdue(overdue, clock: DateTime(2026, 1, 5, 10)), isTrue);
    expect(
      isTaskOverdue(
        _task('b', dueDate: DateTime(2026, 1, 5)),
        clock: DateTime(2026, 1, 5, 10),
      ),
      isFalse,
    );
    expect(
      isTaskOverdue(
        _task('c', dueDate: DateTime(2026, 1, 4), completed: true),
        clock: DateTime(2026, 1, 5),
      ),
      isFalse,
    );
  });
}
