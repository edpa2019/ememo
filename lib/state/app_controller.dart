import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../core/notifications/reminder_scheduler.dart';
import '../core/storage/credential_store.dart';
import '../core/storage/key_value_store.dart';
import '../core/sync/sync_service.dart';
import '../core/sync/webdav_client.dart';
import '../domain/backup_codec.dart';
import '../domain/date_values.dart';
import '../domain/merge.dart';
import '../domain/models/app_data.dart';
import '../domain/models/memo.dart';
import '../domain/models/recurrence.dart';
import '../domain/models/task.dart';
import '../domain/models/task_list.dart';
import '../domain/models/task_step.dart';
import '../domain/todo_rules.dart';

const String kAppDataKey = 'eMemo_app_data_v1';
const String kPendingForceOverwriteKey = 'eMemo_pending_force_overwrite_v1';
const String kCorruptDataBackupKey = 'eMemo_corrupt_data_backup_v1';

const List<int> kListPalette = <int>[
  0xFF2564CF,
  0xFFE74856,
  0xFF0099BC,
  0xFF00B294,
  0xFF8E8CD8,
  0xFFEA005E,
  0xFFC30052,
  0xFFFF8C00,
  0xFF486860,
  0xFF8764B8,
  0xFFC239B3,
  0xFF767676,
];

enum AppArea { todo, memo, settings }

enum MemoFilter { all, pinned, archived }

enum SyncStatus { notConfigured, idle, syncing, success, error }

typedef SyncServiceFactory = SyncService Function(WebDavAccount account);

/// Single application state holder.
///
/// UI reads immutable [AppData] snapshots from this controller; every mutation
/// updates timestamps, schedules local persistence, reminder refresh and a
/// debounced WebDAV sync. Pure task rules and merge algorithms live in the
/// domain layer so they can be unit tested without Flutter widgets.
class AppController extends ChangeNotifier {
  AppController({
    required KeyValueStore store,
    required CredentialStore credentialStore,
    required this._reminders,
    Uuid? uuid,
    DateTime Function()? clock,
    this._allowWebDav = true,
    SyncServiceFactory? syncServiceFactory,
  }) : _store = store,
       _credentials = credentialStore,
       _uuid = uuid ?? const Uuid(),
       _clock = clock ?? DateTime.now,
       _syncServiceFactory =
           syncServiceFactory ??
           ((account) => SyncService(
             client: WebDavClient(account: account),
             store: store,
           ));

  final KeyValueStore _store;
  final CredentialStore _credentials;
  final ReminderScheduler _reminders;
  final Uuid _uuid;
  final DateTime Function() _clock;
  final bool _allowWebDav;
  final SyncServiceFactory _syncServiceFactory;

  AppData _data = AppData.empty();
  AppData get data => _data;

  WebDavAccount? _account;
  WebDavAccount? get account => _account;
  bool get allowWebDav => _allowWebDav;
  bool get canSync => _allowWebDav && (_account?.isConfigured ?? false);

  SyncStatus _syncStatus = SyncStatus.notConfigured;
  SyncStatus get syncStatus => _syncStatus;
  String _syncMessage = '';
  String get syncMessage => _syncMessage;
  DateTime? _lastSyncAt;
  DateTime? get lastSyncAt => _lastSyncAt;
  bool _syncing = false;
  bool get isSyncing => _syncing;
  Future<SyncResult?>? _activeSync;

  String? _loadWarning;
  String? get loadWarning => _loadWarning;
  String _dataNotice = '';
  String get dataNotice => _dataNotice;
  String _reminderWarning = '';
  String get reminderWarning => _reminderWarning;

  bool _initialized = false;
  bool get initialized => _initialized;

  AppArea _area = AppArea.todo;
  AppArea get area => _area;
  TodoView _todoView = TodoView.myDay;
  TodoView get todoView => _todoView;
  String? _selectedListId;
  String? get selectedListId => _selectedListId;
  MemoFilter _memoFilter = MemoFilter.all;
  MemoFilter get memoFilter => _memoFilter;
  String? _selectedTaskId;
  String? get selectedTaskId => _selectedTaskId;
  String? _selectedMemoId;
  String? get selectedMemoId => _selectedMemoId;

  /// UI intents for the global keyboard shortcuts (Ctrl/Cmd+N and Ctrl/Cmd+F).
  final ValueNotifier<int> focusComposerTick = ValueNotifier<int>(0);
  final ValueNotifier<int> focusSearchTick = ValueNotifier<int>(0);

  int _syncRevision = 0;
  Timer? _saveDebounce;
  Timer? _syncDebounce;
  Timer? _reminderDebounce;
  Timer? _periodicSyncTimer;
  Timer? _midnightTimer;
  StreamSubscription<String>? _tapSubscription;

  // ---------------------------------------------------------------------------
  // Lifecycle
  // ---------------------------------------------------------------------------

  Future<void> initialize() async {
    String? raw;
    try {
      raw = await _store.read(kAppDataKey);
    } catch (error) {
      _loadWarning = '读取本地数据失败：$error';
    }
    if (raw != null && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! Map) throw const FormatException('顶层不是对象');
        _data = AppData.fromJson(Map<String, dynamic>.from(decoded));
      } catch (error) {
        _loadWarning = '本地数据文件损坏，已保留原始内容并启用空白数据：$error';
        try {
          await _store.write(kCorruptDataBackupKey, raw);
        } catch (_) {}
        _data = AppData.empty();
      }
    }
    _data = applyMyDayRollover(_data, clock: _clock());

    if (_allowWebDav) {
      try {
        _account = await _credentials.load();
      } catch (error) {
        _loadWarning = '读取坚果云授权信息失败：$error';
      }
    }
    _syncStatus = canSync ? SyncStatus.idle : SyncStatus.notConfigured;

    _tapSubscription = _reminders.notificationTaps.listen(_onNotificationTap);
    try {
      await _reminders.initialize();
    } catch (error) {
      _reminderWarning = '系统通知初始化失败：$error';
    }

    _initialized = true;
    await _persistImmediate();
    await _rescheduleRemindersNow();
    _scheduleMidnightTimer();
    _periodicSyncTimer = Timer.periodic(const Duration(minutes: 5), (_) {
      if (canSync && !_syncing) unawaited(syncNow());
    });
    if (canSync) unawaited(syncNow());
    notifyListeners();
  }

  @override
  void dispose() {
    _saveDebounce?.cancel();
    _syncDebounce?.cancel();
    _reminderDebounce?.cancel();
    _periodicSyncTimer?.cancel();
    _midnightTimer?.cancel();
    unawaited(_tapSubscription?.cancel());
    unawaited(_reminders.dispose());
    if (_initialized) {
      unawaited(
        _store
            .write(kAppDataKey, jsonEncode(_data.toJson()))
            .catchError((Object _) {}),
      );
    }
    focusComposerTick.dispose();
    focusSearchTick.dispose();
    super.dispose();
  }

  Future<void> handleAppResumed() async {
    final rolled = applyMyDayRollover(_data, clock: _clock());
    if (!identical(rolled, _data)) {
      _data = rolled;
      _commit();
    }
    if (canSync && !_syncing) {
      final last = _lastSyncAt;
      if (last == null ||
          _clock().difference(last) > const Duration(minutes: 2)) {
        unawaited(syncNow());
      }
    }
  }

  void clearDataNotice() {
    if (_dataNotice.isEmpty) return;
    _dataNotice = '';
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Persistence & sync plumbing
  // ---------------------------------------------------------------------------

  DateTime _now() => _clock().toLocal();

  String _newId() => _uuid.v4();

  Future<void> _persistImmediate() async {
    try {
      await _store.write(kAppDataKey, jsonEncode(_data.toJson()));
    } catch (error) {
      _dataNotice = '保存本地数据失败：$error';
    }
  }

  void _schedulePersist() {
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 180), () {
      unawaited(
        _persistImmediate().then((_) {
          if (_dataNotice.isNotEmpty) notifyListeners();
        }),
      );
    });
  }

  void _scheduleSyncDebounced() {
    if (!canSync) return;
    _syncDebounce?.cancel();
    _syncDebounce = Timer(const Duration(seconds: 4), () {
      if (!_syncing) unawaited(syncNow());
    });
  }

  void _scheduleReminderRefresh() {
    _reminderDebounce?.cancel();
    _reminderDebounce = Timer(const Duration(milliseconds: 350), () {
      unawaited(_rescheduleRemindersNow());
    });
  }

  void _commit({bool scheduleSync = true, bool refreshReminders = false}) {
    _syncRevision++;
    _schedulePersist();
    if (scheduleSync) _scheduleSyncDebounced();
    if (refreshReminders) _scheduleReminderRefresh();
    notifyListeners();
  }

  /// Waits until the debounced local save has been flushed. Useful in tests.
  Future<void> flush() async {
    _saveDebounce?.cancel();
    _syncDebounce?.cancel();
    await _persistImmediate();
  }

  Future<void> _rescheduleRemindersNow() async {
    if (!_initialized) return;
    final tasks = _data.tasks
        .where(
          (task) =>
              !task.isDeleted && !task.isCompleted && task.reminderAt != null,
        )
        .toList(growable: false);
    try {
      await _reminders.reschedule(tasks);
      if (_reminderWarning.isNotEmpty) {
        _reminderWarning = '';
      }
    } catch (error) {
      _reminderWarning = '提醒计划刷新失败：$error';
    }
  }

  void _scheduleMidnightTimer() {
    _midnightTimer?.cancel();
    final now = _now();
    final next = DateTime(now.year, now.month, now.day + 1, 0, 0, 1);
    final delay = next.difference(now);
    _midnightTimer = Timer(
      delay > Duration.zero ? delay : const Duration(seconds: 1),
      () {
        final rolled = applyMyDayRollover(_data, clock: _clock());
        if (!identical(rolled, _data)) {
          _data = rolled;
          _commit();
        }
        _scheduleMidnightTimer();
        if (canSync && !_syncing) unawaited(syncNow());
      },
    );
  }

  void _onNotificationTap(String taskId) {
    openTaskById(taskId);
  }

  // ---------------------------------------------------------------------------
  // Navigation / selection state
  // ---------------------------------------------------------------------------

  TaskListModel? get selectedList =>
      _todoView == TodoView.custom ? _data.listById(_selectedListId) : null;

  TaskModel? get selectedTask => _data.taskById(_selectedTaskId);

  MemoModel? get selectedMemo => _data.memoById(_selectedMemoId);

  void openTodo(TodoView view, {String? listId}) {
    _area = AppArea.todo;
    _todoView = view;
    _selectedListId = view == TodoView.custom ? listId : null;
    _selectedTaskId = null;
    _selectedMemoId = null;
    notifyListeners();
  }

  void openMemoList(MemoFilter filter) {
    _area = AppArea.memo;
    _memoFilter = filter;
    _selectedMemoId = null;
    _selectedTaskId = null;
    notifyListeners();
  }

  void openSettings() {
    _area = AppArea.settings;
    _selectedTaskId = null;
    _selectedMemoId = null;
    notifyListeners();
  }

  void selectTask(String? taskId) {
    if (taskId == null) {
      _selectedTaskId = null;
    } else {
      _area = AppArea.todo;
      _selectedTaskId = taskId;
      _selectedMemoId = null;
    }
    notifyListeners();
  }

  void selectMemo(String? memoId) {
    if (memoId == null) {
      _selectedMemoId = null;
    } else {
      _area = AppArea.memo;
      _selectedMemoId = memoId;
      _selectedTaskId = null;
    }
    notifyListeners();
  }

  /// Opens a task from a memo link, search result or notification.
  void openTaskById(String taskId) {
    final task = _data.taskById(taskId);
    if (task == null) return;
    if (_data.listById(task.listId) == null) return;
    _area = AppArea.todo;
    _todoView = TodoView.custom;
    _selectedListId = task.listId;
    _selectedTaskId = task.id;
    _selectedMemoId = null;
    notifyListeners();
  }

  /// Opens a memo from a task link.
  void openMemoById(String memoId) {
    final memo = _data.memoById(memoId);
    if (memo == null) return;
    _area = AppArea.memo;
    _memoFilter = memo.isArchived ? MemoFilter.archived : MemoFilter.all;
    _selectedMemoId = memo.id;
    _selectedTaskId = null;
    notifyListeners();
  }

  void requestFocusComposer() => focusComposerTick.value++;

  void requestFocusSearch() => focusSearchTick.value++;

  void _sanitizeSelection() {
    if (_selectedTaskId != null && _data.taskById(_selectedTaskId) == null) {
      _selectedTaskId = null;
    }
    if (_selectedMemoId != null && _data.memoById(_selectedMemoId) == null) {
      _selectedMemoId = null;
    }
    if (_todoView == TodoView.custom &&
        _data.listById(_selectedListId) == null) {
      _todoView = TodoView.myDay;
      _selectedListId = null;
      _selectedTaskId = null;
    }
  }

  // ---------------------------------------------------------------------------
  // Lists
  // ---------------------------------------------------------------------------

  int _nextListColor() {
    final used = _data.activeLists.map((list) => list.colorValue).toSet();
    for (final color in kListPalette) {
      if (!used.contains(color)) return color;
    }
    return kListPalette[_data.activeLists.length % kListPalette.length];
  }

  TaskListModel? createList(String rawName) {
    final name = rawName.trim();
    if (name.isEmpty) return null;
    final now = _now();
    final list = TaskListModel(
      id: _newId(),
      name: name,
      colorValue: _nextListColor(),
      createdAt: now,
      updatedAt: now,
    );
    _data = _data.upsertList(list);
    _commit();
    return list;
  }

  void renameList(String listId, String rawName) {
    final list = _data.listById(listId);
    final name = rawName.trim();
    if (list == null || name.isEmpty || name == list.name) return;
    _data = _data.upsertList(list.copyWith(name: name, updatedAt: _now()));
    _commit();
  }

  void deleteList(String listId) {
    final list = _data.listById(listId);
    if (list == null) return;
    final now = _now();
    final deletedTaskIds = _data.tasks
        .where((task) => task.listId == listId && !task.isDeleted)
        .map((task) => task.id)
        .toSet();
    final lists = _data.lists
        .map(
          (item) => item.id == listId
              ? item.copyWith(deletedAt: now, updatedAt: now)
              : item,
        )
        .toList(growable: false);
    final tasks = _data.tasks
        .map((task) {
          if (!deletedTaskIds.contains(task.id)) return task;
          return task.copyWith(deletedAt: now, updatedAt: now);
        })
        .toList(growable: false);
    _data = _data.copyWith(lists: lists, tasks: tasks);
    _data = _removeTaskLinksFromMemos(deletedTaskIds, now);
    if (_todoView == TodoView.custom && _selectedListId == listId) {
      _todoView = TodoView.myDay;
      _selectedListId = null;
      _selectedTaskId = null;
    } else if (deletedTaskIds.contains(_selectedTaskId)) {
      _selectedTaskId = null;
    }
    _commit(refreshReminders: true);
  }

  /// Ensures a default "任务" list exists without committing.
  TaskListModel _ensureInboxList(DateTime now) {
    for (final list in _data.activeLists) {
      if (list.name == kDefaultInboxName) return list;
    }
    final inbox = TaskListModel(
      id: _newId(),
      name: kDefaultInboxName,
      colorValue: _nextListColor(),
      createdAt: now,
      updatedAt: now,
    );
    _data = _data.upsertList(inbox);
    return inbox;
  }

  double _topSortOrder(String listId) {
    double? min;
    for (final task in _data.tasks) {
      if (task.isDeleted || task.listId != listId) continue;
      if (min == null || task.sortOrder < min) min = task.sortOrder;
    }
    return min == null ? 0 : min - 1;
  }

  double _topMyDayOrder({String? excludeId}) {
    double? min;
    for (final task in _data.tasks) {
      if (task.isDeleted || !task.inMyDay || task.id == excludeId) continue;
      if (min == null || task.myDaySortOrder < min) min = task.myDaySortOrder;
    }
    return min == null ? 0 : min - 1;
  }

  // ---------------------------------------------------------------------------
  // Tasks
  // ---------------------------------------------------------------------------

  /// Adds a task with the flags implied by the current smart list. Returns null
  /// when the title is blank.
  TaskModel? addTaskInCurrentView(String rawTitle) {
    final title = rawTitle.trim();
    if (title.isEmpty) return null;
    final now = _now();
    String listId;
    if (_todoView == TodoView.custom &&
        _data.listById(_selectedListId) != null) {
      listId = _selectedListId!;
    } else {
      listId = _ensureInboxList(now).id;
    }

    final inMyDay = _todoView == TodoView.myDay;
    final isImportant = _todoView == TodoView.important;
    final dueDate = _todoView == TodoView.planned ? todayDate(now) : null;
    final sortOrder = _topSortOrder(listId);
    final task = TaskModel(
      id: _newId(),
      listId: listId,
      title: title,
      dueDate: dueDate,
      isImportant: isImportant,
      createdAt: now,
      updatedAt: now,
      inMyDay: inMyDay,
      myDayAddedAt: inMyDay ? now : null,
      sortOrder: sortOrder,
      myDaySortOrder: inMyDay ? _topMyDayOrder() : 0,
    );
    _data = _data.upsertTask(task);
    _commit();
    return task;
  }

  TaskModel? _taskForEdit(String taskId) {
    final task = _data.taskById(taskId);
    return task;
  }

  void updateTaskTitle(String taskId, String title) {
    final task = _taskForEdit(taskId);
    if (task == null || task.title == title) return;
    _data = _data.upsertTask(task.copyWith(title: title, updatedAt: _now()));
    _commit();
  }

  void updateTaskNotes(String taskId, String notes) {
    final task = _taskForEdit(taskId);
    if (task == null || task.notes == notes) return;
    _data = _data.upsertTask(task.copyWith(notes: notes, updatedAt: _now()));
    _commit();
  }

  void setTaskImportant(String taskId, bool important) {
    final task = _taskForEdit(taskId);
    if (task == null || task.isImportant == important) return;
    _data = _data.upsertTask(
      task.copyWith(isImportant: important, updatedAt: _now()),
    );
    _commit();
  }

  void toggleTaskImportant(String taskId) {
    final task = _taskForEdit(taskId);
    if (task == null) return;
    setTaskImportant(taskId, !task.isImportant);
  }

  void setTaskDueDate(String taskId, DateTime? date) {
    final task = _taskForEdit(taskId);
    if (task == null) return;
    final normalized = date == null ? null : dateOnly(date);
    final same =
        (normalized == null && task.dueDate == null) ||
        (normalized != null &&
            task.dueDate != null &&
            isSameCalendarDay(normalized, task.dueDate));
    if (same) return;
    var updated = task.copyWith(dueDate: normalized, updatedAt: _now());
    if (normalized == null && task.recurrence != null) {
      updated = updated.copyWith(recurrence: null);
    }
    _data = _data.upsertTask(updated);
    _commit(refreshReminders: true);
  }

  void setTaskReminder(String taskId, DateTime? reminderAt) {
    final task = _taskForEdit(taskId);
    if (task == null) return;
    if (task.reminderAt == reminderAt) return;
    _data = _data.upsertTask(
      task.copyWith(reminderAt: reminderAt, updatedAt: _now()),
    );
    _commit(refreshReminders: true);
  }

  void setTaskRecurrence(String taskId, RecurrenceRule? rule) {
    final task = _taskForEdit(taskId);
    if (task == null) return;
    if (task.recurrence == rule) return;
    final now = _now();
    var updated = task.copyWith(recurrence: rule, updatedAt: now);
    if (rule != null && updated.dueDate == null) {
      updated = updated.copyWith(dueDate: todayDate(now));
    }
    _data = _data.upsertTask(updated);
    _commit();
  }

  void setTaskInMyDay(String taskId, bool inMyDay) {
    final task = _taskForEdit(taskId);
    if (task == null || task.inMyDay == inMyDay) return;
    final now = _now();
    final updated = inMyDay
        ? task.copyWith(
            inMyDay: true,
            myDayAddedAt: now,
            myDaySortOrder: _topMyDayOrder(excludeId: task.id),
            updatedAt: now,
          )
        : task.copyWith(
            inMyDay: false,
            myDayAddedAt: null,
            myDaySortOrder: 0,
            updatedAt: now,
          );
    _data = _data.upsertTask(updated);
    _commit();
  }

  void toggleTaskInMyDay(String taskId) {
    final task = _taskForEdit(taskId);
    if (task == null) return;
    setTaskInMyDay(taskId, !task.inMyDay);
  }

  void addTaskToMyDay(String taskId) => setTaskInMyDay(taskId, true);

  void removeTaskFromMyDay(String taskId) => setTaskInMyDay(taskId, false);

  void _applyCompletion(TaskModel task, DateTime now) {
    var updated = task.copyWith(
      isCompleted: true,
      completedAt: now,
      updatedAt: now,
    );
    TaskModel? next;
    final rule = task.recurrence;
    if (rule != null &&
        task.dueDate != null &&
        task.spawnedNextTaskId == null) {
      final nextDue = nextOccurrenceDate(
        rule: rule,
        dueDate: task.dueDate!,
        completedAt: now,
      );
      if (nextDue != null) {
        next = buildNextOccurrence(
          previous: task,
          newTaskId: _newId(),
          newStepId: _newId,
          nextDueDate: nextDue,
          now: now,
        );
        updated = updated.copyWith(spawnedNextTaskId: next.id);
      }
    }
    _data = _data.upsertTask(updated);
    if (next != null) {
      _data = _data.upsertTask(next);
    }
  }

  void toggleTaskComplete(String taskId) {
    final task = _taskForEdit(taskId);
    if (task == null) return;
    final now = _now();
    if (task.isCompleted) {
      _data = _data.upsertTask(
        task.copyWith(isCompleted: false, completedAt: null, updatedAt: now),
      );
    } else {
      _applyCompletion(task, now);
    }
    _commit(refreshReminders: true);
  }

  void addTaskStep(String taskId, String rawTitle) {
    final task = _taskForEdit(taskId);
    final title = rawTitle.trim();
    if (task == null || title.isEmpty) return;
    final step = TaskStepModel(id: _newId(), title: title);
    _data = _data.upsertTask(
      task.copyWith(
        steps: <TaskStepModel>[...task.steps, step],
        updatedAt: _now(),
      ),
    );
    _commit();
  }

  void toggleTaskStep(String taskId, String stepId) {
    final task = _taskForEdit(taskId);
    if (task == null) return;
    var changed = false;
    final steps = task.steps
        .map((step) {
          if (step.id != stepId) return step;
          changed = true;
          return step.copyWith(isCompleted: !step.isCompleted);
        })
        .toList(growable: false);
    if (!changed) return;
    _data = _data.upsertTask(task.copyWith(steps: steps, updatedAt: _now()));
    _commit();
  }

  void removeTaskStep(String taskId, String stepId) {
    final task = _taskForEdit(taskId);
    if (task == null) return;
    final steps = task.steps
        .where((step) => step.id != stepId)
        .toList(growable: false);
    if (steps.length == task.steps.length) return;
    _data = _data.upsertTask(task.copyWith(steps: steps, updatedAt: _now()));
    _commit();
  }

  AppData _removeTaskLinksFromMemos(Set<String> taskIds, DateTime now) {
    if (taskIds.isEmpty) return _data;
    var changed = false;
    final memos = _data.memos
        .map((memo) {
          if (memo.isDeleted) return memo;
          final remaining = memo.linkedTaskIds
              .where((taskId) => !taskIds.contains(taskId))
              .toList(growable: false);
          if (remaining.length == memo.linkedTaskIds.length) return memo;
          changed = true;
          return memo.copyWith(linkedTaskIds: remaining, updatedAt: now);
        })
        .toList(growable: false);
    return changed ? _data.copyWith(memos: memos) : _data;
  }

  void deleteTask(String taskId) {
    final task = _taskForEdit(taskId);
    if (task == null) return;
    final now = _now();
    _data = _data.upsertTask(task.copyWith(deletedAt: now, updatedAt: now));
    _data = _removeTaskLinksFromMemos(<String>{taskId}, now);
    if (_selectedTaskId == taskId) _selectedTaskId = null;
    _commit(refreshReminders: true);
  }

  void moveTaskToList(String taskId, String listId) {
    final task = _taskForEdit(taskId);
    final target = _data.listById(listId);
    if (task == null || target == null || task.listId == listId) return;
    final now = _now();
    _data = _data.upsertTask(
      task.copyWith(
        listId: listId,
        sortOrder: _topSortOrder(listId),
        updatedAt: now,
      ),
    );
    _commit();
  }

  /// Reorders active tasks inside a reorderable view ("My Day" or a custom
  /// list). [newIndex] is the final destination index as delivered by
  /// `ReorderableListView.onReorderItem` (already adjusted for the removed item).
  void reorderTasks({
    required TodoView view,
    String? listId,
    required int oldIndex,
    required int newIndex,
  }) {
    if (view != TodoView.myDay && view != TodoView.custom) return;
    final current = activeTasksForView(
      _data,
      view: view,
      listId: listId,
      clock: _clock(),
    );
    if (oldIndex < 0 || oldIndex >= current.length) return;
    final targetIndex = newIndex.clamp(0, current.length - 1);
    if (targetIndex == oldIndex) return;

    final reordered = List<TaskModel>.of(current);
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(targetIndex, moved);
    final now = _now();
    final updates = <String, TaskModel>{};
    for (var i = 0; i < reordered.length; i++) {
      final task = reordered[i];
      final changed = view == TodoView.myDay
          ? task.myDaySortOrder != i.toDouble()
          : task.sortOrder != i.toDouble();
      if (!changed) continue;
      updates[task.id] = view == TodoView.myDay
          ? task.copyWith(myDaySortOrder: i.toDouble(), updatedAt: now)
          : task.copyWith(sortOrder: i.toDouble(), updatedAt: now);
    }
    if (updates.isEmpty) return;
    final tasks = _data.tasks
        .map((task) => updates[task.id] ?? task)
        .toList(growable: false);
    _data = _data.copyWith(tasks: tasks);
    _commit();
  }

  // Batch operations intentionally commit once, so a multi-selection produces
  // one sync revision and one set of timestamps.

  int batchComplete(Iterable<String> ids) {
    final now = _now();
    var count = 0;
    for (final id in ids.toSet()) {
      final task = _taskForEdit(id);
      if (task == null || task.isCompleted) continue;
      _applyCompletion(task, now);
      count++;
    }
    if (count > 0) _commit(refreshReminders: true);
    return count;
  }

  int batchSetImportant(Iterable<String> ids, bool important) {
    final now = _now();
    var count = 0;
    for (final id in ids.toSet()) {
      final task = _taskForEdit(id);
      if (task == null || task.isImportant == important) continue;
      _data = _data.upsertTask(
        task.copyWith(isImportant: important, updatedAt: now),
      );
      count++;
    }
    if (count > 0) _commit();
    return count;
  }

  int batchMove(Iterable<String> ids, String listId) {
    final target = _data.listById(listId);
    if (target == null) return 0;
    final now = _now();
    final moving = <TaskModel>[];
    for (final id in ids.toSet()) {
      final task = _taskForEdit(id);
      if (task == null || task.listId == listId) continue;
      moving.add(task);
    }
    if (moving.isEmpty) return 0;
    var order = _topSortOrder(listId) - (moving.length - 1);
    for (final task in moving) {
      _data = _data.upsertTask(
        task.copyWith(listId: listId, sortOrder: order, updatedAt: now),
      );
      order += 1;
    }
    _commit();
    return moving.length;
  }

  int batchDelete(Iterable<String> ids) {
    final now = _now();
    final targets = <String>{};
    for (final id in ids.toSet()) {
      if (_taskForEdit(id) != null) targets.add(id);
    }
    if (targets.isEmpty) return 0;
    final tasks = _data.tasks
        .map((task) {
          if (!targets.contains(task.id)) return task;
          return task.copyWith(deletedAt: now, updatedAt: now);
        })
        .toList(growable: false);
    _data = _data.copyWith(tasks: tasks);
    _data = _removeTaskLinksFromMemos(targets, now);
    if (targets.contains(_selectedTaskId)) _selectedTaskId = null;
    _commit(refreshReminders: true);
    return targets.length;
  }

  // ---------------------------------------------------------------------------
  // Memos
  // ---------------------------------------------------------------------------

  MemoModel? createMemo() {
    final now = _now();
    final memo = MemoModel(
      id: _newId(),
      title: '',
      body: '',
      createdAt: now,
      updatedAt: now,
    );
    _data = _data.upsertMemo(memo);
    _area = AppArea.memo;
    _memoFilter = MemoFilter.all;
    _selectedMemoId = memo.id;
    _selectedTaskId = null;
    _commit();
    return memo;
  }

  MemoModel? _memoForEdit(String memoId) => _data.memoById(memoId);

  void updateMemoTitle(String memoId, String title) {
    final memo = _memoForEdit(memoId);
    if (memo == null || memo.title == title) return;
    _data = _data.upsertMemo(memo.copyWith(title: title, updatedAt: _now()));
    _commit();
  }

  void updateMemoBody(String memoId, String body) {
    final memo = _memoForEdit(memoId);
    if (memo == null || memo.body == body) return;
    _data = _data.upsertMemo(memo.copyWith(body: body, updatedAt: _now()));
    _commit();
  }

  void setMemoCategory(String memoId, String? rawCategory) {
    final memo = _memoForEdit(memoId);
    if (memo == null) return;
    final name = rawCategory?.trim();
    final normalized = (name == null || name.isEmpty) ? null : name;
    if (memo.category == normalized) return;
    _data = _data.upsertMemo(
      memo.copyWith(category: normalized, updatedAt: _now()),
    );
    _commit();
  }

  void addMemoTag(String memoId, String rawTag) {
    final memo = _memoForEdit(memoId);
    final tag = rawTag.trim();
    if (memo == null || tag.isEmpty) return;
    if (memo.tags.any(
      (existing) => existing.toLowerCase() == tag.toLowerCase(),
    )) {
      return;
    }
    _data = _data.upsertMemo(
      memo.copyWith(tags: <String>[...memo.tags, tag], updatedAt: _now()),
    );
    _commit();
  }

  void removeMemoTag(String memoId, String tag) {
    final memo = _memoForEdit(memoId);
    if (memo == null) return;
    final tags = memo.tags
        .where((existing) => existing != tag)
        .toList(growable: false);
    if (tags.length == memo.tags.length) return;
    _data = _data.upsertMemo(memo.copyWith(tags: tags, updatedAt: _now()));
    _commit();
  }

  void toggleMemoPinned(String memoId) {
    final memo = _memoForEdit(memoId);
    if (memo == null) return;
    _data = _data.upsertMemo(
      memo.copyWith(isPinned: !memo.isPinned, updatedAt: _now()),
    );
    _commit();
  }

  void toggleMemoArchived(String memoId) {
    final memo = _memoForEdit(memoId);
    if (memo == null) return;
    _data = _data.upsertMemo(
      memo.copyWith(isArchived: !memo.isArchived, updatedAt: _now()),
    );
    _commit();
  }

  void deleteMemo(String memoId) {
    final memo = _memoForEdit(memoId);
    if (memo == null) return;
    final now = _now();
    _data = _data.upsertMemo(memo.copyWith(deletedAt: now, updatedAt: now));
    if (_selectedMemoId == memoId) _selectedMemoId = null;
    _commit();
  }

  void linkTaskToMemo(String memoId, String taskId) {
    final memo = _memoForEdit(memoId);
    final task = _taskForEdit(taskId);
    if (memo == null || task == null) return;
    if (memo.linkedTaskIds.contains(taskId)) return;
    _data = _data.upsertMemo(
      memo.copyWith(
        linkedTaskIds: <String>[...memo.linkedTaskIds, taskId],
        updatedAt: _now(),
      ),
    );
    _commit();
  }

  void unlinkTaskFromMemo(String memoId, String taskId) {
    final memo = _memoForEdit(memoId);
    if (memo == null) return;
    final linked = memo.linkedTaskIds
        .where((existing) => existing != taskId)
        .toList(growable: false);
    if (linked.length == memo.linkedTaskIds.length) return;
    _data = _data.upsertMemo(
      memo.copyWith(linkedTaskIds: linked, updatedAt: _now()),
    );
    _commit();
  }

  List<MemoModel> memosForTask(String taskId) {
    final memos = _data.memos
        .where((memo) => !memo.isDeleted && memo.linkedTaskIds.contains(taskId))
        .toList();
    memos.sort(_compareMemos);
    return memos;
  }

  List<TaskModel> tasksForMemo(MemoModel memo) {
    final tasks = <TaskModel>[];
    for (final id in memo.linkedTaskIds) {
      final task = _data.taskById(id);
      if (task != null && _data.listById(task.listId) != null) {
        tasks.add(task);
      }
    }
    return tasks;
  }

  List<String> get allMemoTags {
    final tags = <String>{};
    for (final memo in _data.memos) {
      if (memo.isDeleted) continue;
      tags.addAll(memo.tags);
    }
    final sorted = tags.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return sorted;
  }

  List<String> get allMemoCategories {
    final categories = <String>{};
    for (final memo in _data.memos) {
      if (memo.isDeleted) continue;
      final category = memo.category;
      if (category != null && category.isNotEmpty) categories.add(category);
    }
    final sorted = categories.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return sorted;
  }

  /// Memos matching a sidebar filter, optional tag/category and full-text
  /// query. Pinned memos sort first, then most recently updated.
  List<MemoModel> visibleMemos({
    MemoFilter? filter,
    String? tag,
    String? category,
    String query = '',
  }) {
    final activeFilter = filter ?? _memoFilter;
    final search = query.trim().toLowerCase();
    final memos = _data.memos.where((memo) {
      if (memo.isDeleted) return false;
      switch (activeFilter) {
        case MemoFilter.all:
          if (memo.isArchived) return false;
        case MemoFilter.pinned:
          if (memo.isArchived || !memo.isPinned) return false;
        case MemoFilter.archived:
          if (!memo.isArchived) return false;
      }
      if (tag != null && !memo.tags.contains(tag)) return false;
      if (category != null && memo.category != category) return false;
      if (search.isNotEmpty &&
          !memo.title.toLowerCase().contains(search) &&
          !memo.body.toLowerCase().contains(search)) {
        return false;
      }
      return true;
    }).toList();
    memos.sort(_compareMemos);
    return memos;
  }

  int _compareMemos(MemoModel a, MemoModel b) {
    if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
    final byUpdated = b.updatedAt.compareTo(a.updatedAt);
    if (byUpdated != 0) return byUpdated;
    return a.id.compareTo(b.id);
  }

  // ---------------------------------------------------------------------------
  // JSON backup / restore
  // ---------------------------------------------------------------------------

  String buildBackupJson() => BackupCodec.encode(_data, exportedAt: _clock());

  String suggestBackupFileName() => BackupCodec.fileName(clock: _clock());

  /// Whole-dataset replacement, followed by an intentional overwrite of the
  /// remote sync file (never merged) on the next successful sync.
  Future<void> restoreBackup(AppData incoming) async {
    _saveDebounce?.cancel();
    _syncDebounce?.cancel();
    _reminderDebounce?.cancel();
    _data = applyMyDayRollover(incoming, clock: _clock());
    _sanitizeSelection();
    _area = AppArea.todo;
    _todoView = TodoView.myDay;
    _selectedListId = null;
    _selectedTaskId = null;
    _selectedMemoId = null;
    _syncRevision++;
    try {
      await _store.write(kPendingForceOverwriteKey, '1');
    } catch (error) {
      _dataNotice = '无法记录恢复标记：$error';
    }
    await _persistImmediate();
    await _rescheduleRemindersNow();
    notifyListeners();
    if (canSync) {
      if (_syncing) {
        _scheduleSyncDebounced();
      } else {
        unawaited(syncNow());
      }
    }
  }

  ImportMergeResult importBackup(AppData incoming) {
    final result = mergeImportedData(
      local: _data,
      incoming: incoming,
      now: _now(),
      newId: _newId,
    );
    _data = applyMyDayRollover(result.data, clock: _clock());
    _sanitizeSelection();
    _commit(refreshReminders: true);
    return result;
  }

  // ---------------------------------------------------------------------------
  // WebDAV configuration & sync
  // ---------------------------------------------------------------------------

  static WebDavAccount _normalizeAccount(WebDavAccount account) {
    var baseUrl = account.baseUrl.trim();
    if (baseUrl.isNotEmpty && !baseUrl.endsWith('/')) baseUrl = '$baseUrl/';
    var remotePath = account.remotePath.trim().replaceAll('\\', '/');
    while (remotePath.startsWith('/')) {
      remotePath = remotePath.substring(1);
    }
    return account.copyWith(
      baseUrl: baseUrl,
      remotePath: remotePath,
      username: account.username.trim(),
    );
  }

  Future<void> saveWebDavAccount(WebDavAccount account) async {
    if (!_allowWebDav) return;
    final normalized = _normalizeAccount(account);
    try {
      await _credentials.save(normalized);
    } catch (error) {
      _dataNotice = '保存坚果云授权信息失败：$error';
      notifyListeners();
      return;
    }
    _account = normalized;
    _syncStatus = canSync ? SyncStatus.idle : SyncStatus.notConfigured;
    _syncMessage = '';
    notifyListeners();
    if (canSync) {
      _scheduleSyncDebounced();
    }
  }

  Future<void> clearWebDavAccount() async {
    try {
      await _credentials.clear();
    } catch (error) {
      _dataNotice = '清除坚果云授权信息失败：$error';
      notifyListeners();
      return;
    }
    _account = null;
    _syncStatus = SyncStatus.notConfigured;
    _syncMessage = '';
    _syncDebounce?.cancel();
    notifyListeners();
  }

  Future<void> requestNotificationPermission() async {
    try {
      await _reminders.requestNotificationPermission();
    } catch (error) {
      _reminderWarning = '请求通知权限失败：$error';
      notifyListeners();
    }
  }

  Future<void> requestExactAlarmPermission() async {
    try {
      await _reminders.requestExactAlarmPermission();
      await _rescheduleRemindersNow();
      notifyListeners();
    } catch (error) {
      _reminderWarning = '请求精确闹钟权限失败：$error';
      notifyListeners();
    }
  }

  Future<String?> testWebDavConnection(WebDavAccount candidate) async {
    final normalized = _normalizeAccount(candidate);
    if (!normalized.isConfigured) return '请填写完整的服务器地址、账号和应用密码。';
    final client = WebDavClient(account: normalized);
    try {
      await client.testConnection();
      return null;
    } on WebDavException catch (error) {
      return error.message;
    } catch (error) {
      return '连接测试失败：$error';
    } finally {
      client.close();
    }
  }

  /// Runs a sync now (or joins the in-flight one). Returns `null` only when
  /// sync is not configured.
  Future<SyncResult?> syncNow({bool manual = false}) {
    if (!canSync) {
      if (manual) {
        _syncStatus = SyncStatus.notConfigured;
        _syncMessage = '尚未配置坚果云 WebDAV。';
        notifyListeners();
      }
      return Future<SyncResult?>.value();
    }
    final active = _activeSync;
    if (active != null) return active;
    final future = _runSync();
    _activeSync = future;
    future.whenComplete(() {
      if (identical(_activeSync, future)) _activeSync = null;
    });
    return future;
  }

  Future<SyncResult?> _runSync() async {
    final account = _account;
    if (account == null || !account.isConfigured) return null;
    _syncing = true;
    _syncStatus = SyncStatus.syncing;
    _syncMessage = '正在同步…';
    notifyListeners();

    final localAtStart = _data;
    final revisionAtStart = _syncRevision;
    SyncResult result;
    try {
      final force = (await _store.read(kPendingForceOverwriteKey)) == '1';
      final service = _syncServiceFactory(account);
      result = await service.synchronize(
        local: localAtStart,
        clock: _clock(),
        forceOverwriteRemote: force,
      );
      if (result.ok && result.data != null) {
        if (force) {
          await _store.remove(kPendingForceOverwriteKey);
        }
        final needsFollowUp = revisionAtStart != _syncRevision;
        if (!needsFollowUp) {
          await _adoptSynced(result.data!);
        } else {
          // Local edits arrived while the network request was running. Rebase
          // them on the newly uploaded snapshot instead of losing them.
          final late = mergeSnapshots(
            base: localAtStart,
            local: _data,
            remote: result.data!,
          );
          await _adoptSynced(late.data);
        }
        _lastSyncAt = result.syncedAt ?? _now();
        _syncStatus = SyncStatus.success;
        _syncMessage = result.message;
        if (needsFollowUp) {
          _scheduleSyncDebounced();
        }
      } else {
        _syncStatus = SyncStatus.error;
        _syncMessage = result.message;
      }
    } catch (error) {
      result = SyncResult.failure('同步失败：$error');
      _syncStatus = SyncStatus.error;
      _syncMessage = result.message;
      _lastSyncAt = null;
    } finally {
      _syncing = false;
      notifyListeners();
    }
    return result;
  }

  Future<void> _adoptSynced(AppData incoming) async {
    final rolled = applyMyDayRollover(incoming, clock: _clock());
    final rolloverChanged = !identical(rolled, incoming);
    _data = rolled;
    if (rolloverChanged) {
      _syncRevision++;
      _scheduleSyncDebounced();
    }
    _sanitizeSelection();
    await _persistImmediate();
    await _rescheduleRemindersNow();
  }
}
