import 'dart:math' as math;

import 'date_values.dart';
import 'models/app_data.dart';
import 'models/recurrence.dart';
import 'models/task.dart';
import 'models/task_step.dart';

/// Destinations shown in the sidebar. Custom lists are addressed with
/// [TodoView.custom] plus a list id.
enum TodoView { myDay, important, planned, all, custom }

bool taskBelongsToActiveList(AppData data, TaskModel task) {
  return data.listById(task.listId) != null;
}

bool _matchesView(AppData data, TaskModel task, TodoView view, String? listId) {
  if (task.isDeleted || !taskBelongsToActiveList(data, task)) return false;
  return switch (view) {
    TodoView.myDay => task.inMyDay,
    TodoView.important => task.isImportant,
    TodoView.planned => task.dueDate != null || task.reminderAt != null,
    TodoView.all => true,
    TodoView.custom => task.listId == listId,
  };
}

List<TaskModel> activeTasksForView(
  AppData data, {
  required TodoView view,
  String? listId,
  DateTime? clock,
}) {
  final today = todayDate(clock);
  final tasks = data.tasks
      .where(
        (task) => !task.isCompleted && _matchesView(data, task, view, listId),
      )
      .toList();

  switch (view) {
    case TodoView.myDay:
      tasks.sort((a, b) {
        final byOrder = a.myDaySortOrder.compareTo(b.myDaySortOrder);
        if (byOrder != 0) return byOrder;
        return b.createdAt.compareTo(a.createdAt);
      });
    case TodoView.custom:
      tasks.sort((a, b) {
        final byOrder = a.sortOrder.compareTo(b.sortOrder);
        if (byOrder != 0) return byOrder;
        return b.createdAt.compareTo(a.createdAt);
      });
    case TodoView.planned:
      tasks.sort((a, b) => _comparePlanned(a, b));
    case TodoView.important:
    case TodoView.all:
      tasks.sort((a, b) => _compareByDueThenRecent(a, b, today));
  }
  return tasks;
}

List<TaskModel> completedTasksForView(
  AppData data, {
  required TodoView view,
  String? listId,
  DateTime? clock,
}) {
  final today = todayDate(clock);
  final tasks = data.tasks
      .where(
        (task) => task.isCompleted && _matchesView(data, task, view, listId),
      )
      .where((task) {
        if (view != TodoView.myDay) return true;
        // "My Day" only keeps tasks completed today. Older completed tasks are
        // cleared by the daily rollover and must not reappear there.
        return task.inMyDay && isSameCalendarDay(task.completedAt, today);
      })
      .toList();
  tasks.sort((a, b) {
    final byCompleted = (b.completedAt ?? b.updatedAt).compareTo(
      a.completedAt ?? a.updatedAt,
    );
    if (byCompleted != 0) return byCompleted;
    return a.id.compareTo(b.id);
  });
  return tasks;
}

int _comparePlanned(TaskModel a, TaskModel b) {
  final aDate =
      a.dueDate ?? (a.reminderAt == null ? null : dateOnly(a.reminderAt!));
  final bDate =
      b.dueDate ?? (b.reminderAt == null ? null : dateOnly(b.reminderAt!));
  if (aDate != null && bDate != null) {
    final byDate = aDate.compareTo(bDate);
    if (byDate != 0) return byDate;
  } else if (aDate != null) {
    return -1;
  } else if (bDate != null) {
    return 1;
  }
  if (a.reminderAt != null && b.reminderAt != null) {
    final byReminder = a.reminderAt!.compareTo(b.reminderAt!);
    if (byReminder != 0) return byReminder;
  } else if (a.reminderAt != null) {
    return -1;
  } else if (b.reminderAt != null) {
    return 1;
  }
  return b.updatedAt.compareTo(a.updatedAt);
}

int _compareByDueThenRecent(TaskModel a, TaskModel b, DateTime today) {
  final aDate =
      a.dueDate ?? (a.reminderAt == null ? null : dateOnly(a.reminderAt!));
  final bDate =
      b.dueDate ?? (b.reminderAt == null ? null : dateOnly(b.reminderAt!));
  if (aDate != null && bDate != null) {
    final byDate = aDate.compareTo(bDate);
    if (byDate != 0) return byDate;
  } else if (aDate != null) {
    return -1;
  } else if (bDate != null) {
    return 1;
  }
  return b.updatedAt.compareTo(a.updatedAt);
}

/// Removes completed "My Day" items when the calendar day changes.
///
/// Unfinished items deliberately stay: they are the carry-over behaviour. If a
/// task is un-completed after it has already been rolled over, it returns to
/// its owning list only, not to My Day.
AppData applyMyDayRollover(AppData data, {DateTime? clock}) {
  final now = (clock ?? DateTime.now()).toLocal();
  final today = dateOnly(now);
  var changed = false;
  final tasks = data.tasks
      .map((task) {
        final shouldClear =
            task.inMyDay &&
            task.isCompleted &&
            !isSameCalendarDay(task.completedAt, today);
        if (!shouldClear) return task;
        changed = true;
        return task.copyWith(
          inMyDay: false,
          myDayAddedAt: null,
          myDaySortOrder: 0,
          updatedAt: now,
        );
      })
      .toList(growable: false);
  if (!changed) return data;
  return data.copyWith(tasks: tasks);
}

bool isTaskOverdue(TaskModel task, {DateTime? clock}) {
  if (task.isCompleted || task.dueDate == null) return false;
  return dateOnly(task.dueDate!).isBefore(todayDate(clock));
}

/// Returns the next occurrence date, measured on the original cadence and
/// always strictly after the day the previous task was completed.
///
/// Example: a Monday weekly task completed on Wednesday recurs the following
/// Monday. An overdue daily task skips missed days instead of immediately
/// producing another overdue occurrence.
DateTime? nextOccurrenceDate({
  required RecurrenceRule rule,
  required DateTime dueDate,
  required DateTime completedAt,
}) {
  final anchor = dateOnly(dueDate);
  final completedDay = dateOnly(completedAt.toLocal());
  final end = rule.endDate == null ? null : dateOnly(rule.endDate!);

  int initialStep;
  switch (rule.frequency) {
    case RecurrenceFrequency.daily:
      initialStep = math.max(
        1,
        completedDay.difference(anchor).inDays ~/ rule.interval,
      );
    case RecurrenceFrequency.weekly:
      initialStep = math.max(
        1,
        completedDay.difference(anchor).inDays ~/ (7 * rule.interval),
      );
    case RecurrenceFrequency.monthly:
      final monthDiff =
          (completedDay.year - anchor.year) * 12 +
          (completedDay.month - anchor.month);
      initialStep = math.max(1, monthDiff ~/ rule.interval);
    case RecurrenceFrequency.yearly:
      final yearDiff = completedDay.year - anchor.year;
      initialStep = math.max(1, yearDiff ~/ rule.interval);
  }

  var step = initialStep;
  // Guard against accidental pathological input while still supporting very
  // old recurring tasks. Two extra years of iterations is plenty after the
  // estimate above.
  for (var i = 0; i < 10000; i++) {
    final candidate = _occurrenceAt(rule, anchor, step);
    if (candidate.isAfter(completedDay)) {
      if (end != null && candidate.isAfter(end)) return null;
      return candidate;
    }
    step++;
  }
  return null;
}

DateTime _occurrenceAt(RecurrenceRule rule, DateTime anchor, int step) {
  final amount = rule.interval * step;
  switch (rule.frequency) {
    case RecurrenceFrequency.daily:
      return DateTime(anchor.year, anchor.month, anchor.day + amount);
    case RecurrenceFrequency.weekly:
      return DateTime(anchor.year, anchor.month, anchor.day + amount * 7);
    case RecurrenceFrequency.monthly:
      return _addMonthsClamped(anchor, amount);
    case RecurrenceFrequency.yearly:
      return _addMonthsClamped(anchor, amount * 12);
  }
}

DateTime _addMonthsClamped(DateTime anchor, int monthsToAdd) {
  final totalMonths = anchor.year * 12 + (anchor.month - 1) + monthsToAdd;
  final year = totalMonths ~/ 12;
  final monthIndex = totalMonths % 12;
  final month = monthIndex + 1;
  final lastDay = DateTime(year, month + 1, 0).day;
  final day = math.min(anchor.day, lastDay);
  return DateTime(year, month, day);
}

/// Moves a reminder to the next occurrence while preserving its wall-clock
/// time and its offset (in calendar days) from the due date.
DateTime? shiftReminderToOccurrence({
  required DateTime? reminderAt,
  required DateTime? previousDueDate,
  required DateTime nextDueDate,
}) {
  if (reminderAt == null || previousDueDate == null) return null;
  final previous = dateOnly(previousDueDate);
  final next = dateOnly(nextDueDate);
  final dayDelta = DateTime.utc(next.year, next.month, next.day)
      .difference(DateTime.utc(previous.year, previous.month, previous.day))
      .inDays;
  final local = reminderAt.toLocal();
  return DateTime(
    local.year,
    local.month,
    local.day + dayDelta,
    local.hour,
    local.minute,
    local.second,
    local.millisecond,
    local.microsecond,
  );
}

/// Builds the next task for a recurring series after the previous one is
/// completed. Steps keep their wording but start unchecked; membership in My
/// Day is intentionally not copied.
TaskModel buildNextOccurrence({
  required TaskModel previous,
  required String newTaskId,
  required String Function() newStepId,
  required DateTime nextDueDate,
  required DateTime now,
}) {
  final nextReminder = shiftReminderToOccurrence(
    reminderAt: previous.reminderAt,
    previousDueDate: previous.dueDate,
    nextDueDate: nextDueDate,
  );
  return TaskModel(
    id: newTaskId,
    listId: previous.listId,
    title: previous.title,
    notes: previous.notes,
    dueDate: nextDueDate,
    reminderAt: nextReminder,
    isImportant: previous.isImportant,
    isCompleted: false,
    steps: previous.steps
        .map(
          (step) => TaskStepModel(
            id: newStepId(),
            title: step.title,
            isCompleted: false,
          ),
        )
        .toList(growable: false),
    recurrence: previous.recurrence,
    createdAt: now,
    updatedAt: now,
    sortOrder: previous.sortOrder,
    seriesId: previous.seriesId ?? previous.id,
  );
}
