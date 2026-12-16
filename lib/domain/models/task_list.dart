import '../date_values.dart';

class TaskListModel {
  TaskListModel({
    required this.id,
    required this.name,
    required this.colorValue,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  static const Object _unset = Object();

  final String id;
  final String name;
  final int colorValue;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  TaskListModel copyWith({
    String? name,
    int? colorValue,
    DateTime? createdAt,
    DateTime? updatedAt,
    Object? deletedAt = _unset,
  }) {
    return TaskListModel(
      id: id,
      name: name ?? this.name,
      colorValue: colorValue ?? this.colorValue,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: identical(deletedAt, _unset)
          ? this.deletedAt
          : deletedAt as DateTime?,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'colorValue': colorValue,
    'createdAt': encodeInstant(createdAt),
    'updatedAt': encodeInstant(updatedAt),
    'deletedAt': encodeInstant(deletedAt),
  };

  factory TaskListModel.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    return TaskListModel(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFF2564CF,
      createdAt: decodeInstant(json['createdAt']) ?? now,
      updatedAt: decodeInstant(json['updatedAt']) ?? now,
      deletedAt: decodeInstant(json['deletedAt']),
    );
  }
}
