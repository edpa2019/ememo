import 'memo.dart';
import 'task.dart';
import 'task_list.dart';

/// Name used when the app has to create an inbox list implicitly.
const String kDefaultInboxName = '任务';

/// Root aggregate that is persisted locally, synced through Nutstore WebDAV
/// and exported as a JSON backup.
class AppData {
  AppData({
    this.schemaVersion = currentSchemaVersion,
    List<TaskListModel> lists = const <TaskListModel>[],
    List<TaskModel> tasks = const <TaskModel>[],
    List<MemoModel> memos = const <MemoModel>[],
  }) : lists = List.unmodifiable(lists),
       tasks = List.unmodifiable(tasks),
       memos = List.unmodifiable(memos);

  static const int currentSchemaVersion = 1;

  final int schemaVersion;
  final List<TaskListModel> lists;
  final List<TaskModel> tasks;
  final List<MemoModel> memos;

  factory AppData.empty() => AppData();

  AppData copyWith({
    int? schemaVersion,
    List<TaskListModel>? lists,
    List<TaskModel>? tasks,
    List<MemoModel>? memos,
  }) {
    return AppData(
      schemaVersion: schemaVersion ?? this.schemaVersion,
      lists: lists ?? this.lists,
      tasks: tasks ?? this.tasks,
      memos: memos ?? this.memos,
    );
  }

  List<TaskListModel> get activeLists {
    final result = lists.where((list) => !list.isDeleted).toList();
    result.sort((a, b) {
      final byCreated = a.createdAt.compareTo(b.createdAt);
      return byCreated != 0 ? byCreated : a.id.compareTo(b.id);
    });
    return result;
  }

  TaskListModel? listById(String? id, {bool includeDeleted = false}) {
    if (id == null) return null;
    for (final list in lists) {
      if (list.id == id && (includeDeleted || !list.isDeleted)) return list;
    }
    return null;
  }

  TaskModel? taskById(String? id, {bool includeDeleted = false}) {
    if (id == null) return null;
    for (final task in tasks) {
      if (task.id == id && (includeDeleted || !task.isDeleted)) return task;
    }
    return null;
  }

  MemoModel? memoById(String? id, {bool includeDeleted = false}) {
    if (id == null) return null;
    for (final memo in memos) {
      if (memo.id == id && (includeDeleted || !memo.isDeleted)) return memo;
    }
    return null;
  }

  /// Replaces a list or removes it if [updated] is null.
  AppData upsertList(TaskListModel updated) {
    final next = <TaskListModel>[];
    var found = false;
    for (final item in lists) {
      if (item.id == updated.id) {
        next.add(updated);
        found = true;
      } else {
        next.add(item);
      }
    }
    if (!found) next.add(updated);
    return copyWith(lists: next);
  }

  /// Replaces a task or removes it if [updated] is null.
  AppData upsertTask(TaskModel updated) {
    final next = <TaskModel>[];
    var found = false;
    for (final item in tasks) {
      if (item.id == updated.id) {
        next.add(updated);
        found = true;
      } else {
        next.add(item);
      }
    }
    if (!found) next.add(updated);
    return copyWith(tasks: next);
  }

  /// Replaces a memo or removes it if [updated] is null.
  AppData upsertMemo(MemoModel updated) {
    final next = <MemoModel>[];
    var found = false;
    for (final item in memos) {
      if (item.id == updated.id) {
        next.add(updated);
        found = true;
      } else {
        next.add(item);
      }
    }
    if (!found) next.add(updated);
    return copyWith(memos: next);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'schemaVersion': schemaVersion,
    'lists': lists.map((item) => item.toJson()).toList(growable: false),
    'tasks': tasks.map((item) => item.toJson()).toList(growable: false),
    'memos': memos.map((item) => item.toJson()).toList(growable: false),
  };

  factory AppData.fromJson(Map<String, dynamic> json) {
    List<Map<String, dynamic>> readRecords(Object? raw) {
      if (raw is! List) return const <Map<String, dynamic>>[];
      return raw
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList(growable: false);
    }

    return AppData(
      schemaVersion:
          (json['schemaVersion'] as num?)?.toInt() ?? currentSchemaVersion,
      lists: readRecords(json['lists'])
          .map(TaskListModel.fromJson)
          .toList(growable: false),
      tasks: readRecords(json['tasks'])
          .map(TaskModel.fromJson)
          .toList(growable: false),
      memos: readRecords(json['memos'])
          .map(MemoModel.fromJson)
          .toList(growable: false),
    );
  }
}
