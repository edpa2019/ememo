import '../date_values.dart';
import 'recurrence.dart';
import 'task_step.dart';

class TaskModel {
  TaskModel({
    required this.id,
    required this.listId,
    required this.title,
    this.notes = '',
    this.dueDate,
    this.reminderAt,
    this.isImportant = false,
    this.isCompleted = false,
    this.completedAt,
    List<TaskStepModel> steps = const <TaskStepModel>[],
    this.recurrence,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.inMyDay = false,
    this.myDayAddedAt,
    this.sortOrder = 0,
    this.myDaySortOrder = 0,
    this.seriesId,
    this.spawnedNextTaskId,
  }) : steps = List.unmodifiable(steps);

  static const Object _unset = Object();

  final String id;
  final String listId;
  final String title;
  final String notes;
  final DateTime? dueDate;
  final DateTime? reminderAt;
  final bool isImportant;
  final bool isCompleted;
  final DateTime? completedAt;
  final List<TaskStepModel> steps;
  final RecurrenceRule? recurrence;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final bool inMyDay;
  final DateTime? myDayAddedAt;
  final double sortOrder;
  final double myDaySortOrder;
  final String? seriesId;

  /// Set once the next occurrence has been created, so un-completing and
  /// re-completing the original task can never generate a duplicate series.
  final String? spawnedNextTaskId;

  bool get isDeleted => deletedAt != null;
  bool get isRecurring => recurrence != null;
  int get completedStepCount => steps.where((step) => step.isCompleted).length;

  TaskModel copyWith({
    String? listId,
    String? title,
    String? notes,
    Object? dueDate = _unset,
    Object? reminderAt = _unset,
    bool? isImportant,
    bool? isCompleted,
    Object? completedAt = _unset,
    List<TaskStepModel>? steps,
    Object? recurrence = _unset,
    DateTime? createdAt,
    DateTime? updatedAt,
    Object? deletedAt = _unset,
    bool? inMyDay,
    Object? myDayAddedAt = _unset,
    double? sortOrder,
    double? myDaySortOrder,
    Object? seriesId = _unset,
    Object? spawnedNextTaskId = _unset,
  }) {
    return TaskModel(
      id: id,
      listId: listId ?? this.listId,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      dueDate: identical(dueDate, _unset) ? this.dueDate : dueDate as DateTime?,
      reminderAt: identical(reminderAt, _unset)
          ? this.reminderAt
          : reminderAt as DateTime?,
      isImportant: isImportant ?? this.isImportant,
      isCompleted: isCompleted ?? this.isCompleted,
      completedAt: identical(completedAt, _unset)
          ? this.completedAt
          : completedAt as DateTime?,
      steps: steps ?? this.steps,
      recurrence: identical(recurrence, _unset)
          ? this.recurrence
          : recurrence as RecurrenceRule?,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: identical(deletedAt, _unset)
          ? this.deletedAt
          : deletedAt as DateTime?,
      inMyDay: inMyDay ?? this.inMyDay,
      myDayAddedAt: identical(myDayAddedAt, _unset)
          ? this.myDayAddedAt
          : myDayAddedAt as DateTime?,
      sortOrder: sortOrder ?? this.sortOrder,
      myDaySortOrder: myDaySortOrder ?? this.myDaySortOrder,
      seriesId: identical(seriesId, _unset)
          ? this.seriesId
          : seriesId as String?,
      spawnedNextTaskId: identical(spawnedNextTaskId, _unset)
          ? this.spawnedNextTaskId
          : spawnedNextTaskId as String?,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'listId': listId,
    'title': title,
    'notes': notes,
    'dueDate': encodeDateOnly(dueDate),
    'reminderAt': encodeInstant(reminderAt),
    'isImportant': isImportant,
    'isCompleted': isCompleted,
    'completedAt': encodeInstant(completedAt),
    'steps': steps.map((step) => step.toJson()).toList(growable: false),
    'recurrence': recurrence?.toJson(),
    'createdAt': encodeInstant(createdAt),
    'updatedAt': encodeInstant(updatedAt),
    'deletedAt': encodeInstant(deletedAt),
    'inMyDay': inMyDay,
    'myDayAddedAt': encodeInstant(myDayAddedAt),
    'sortOrder': sortOrder,
    'myDaySortOrder': myDaySortOrder,
    'seriesId': seriesId,
    'spawnedNextTaskId': spawnedNextTaskId,
  };

  factory TaskModel.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    final rawSteps = json['steps'];
    final rawRecurrence = json['recurrence'];
    return TaskModel(
      id: json['id'] as String? ?? '',
      listId: json['listId'] as String? ?? '',
      title: json['title'] as String? ?? '',
      notes: json['notes'] as String? ?? '',
      dueDate: decodeDateOnly(json['dueDate']),
      reminderAt: decodeInstant(json['reminderAt']),
      isImportant: json['isImportant'] as bool? ?? false,
      isCompleted: json['isCompleted'] as bool? ?? false,
      completedAt: decodeInstant(json['completedAt']),
      steps: rawSteps is List
          ? rawSteps
                .whereType<Map>()
                .map(
                  (step) =>
                      TaskStepModel.fromJson(Map<String, dynamic>.from(step)),
                )
                .toList(growable: false)
          : const <TaskStepModel>[],
      recurrence: rawRecurrence is Map
          ? RecurrenceRule.fromJson(Map<String, dynamic>.from(rawRecurrence))
          : null,
      createdAt: decodeInstant(json['createdAt']) ?? now,
      updatedAt: decodeInstant(json['updatedAt']) ?? now,
      deletedAt: decodeInstant(json['deletedAt']),
      inMyDay: json['inMyDay'] as bool? ?? false,
      myDayAddedAt: decodeInstant(json['myDayAddedAt']),
      sortOrder: (json['sortOrder'] as num?)?.toDouble() ?? 0,
      myDaySortOrder: (json['myDaySortOrder'] as num?)?.toDouble() ?? 0,
      seriesId: json['seriesId'] as String?,
      spawnedNextTaskId: json['spawnedNextTaskId'] as String?,
    );
  }
}
