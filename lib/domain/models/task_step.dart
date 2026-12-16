class TaskStepModel {
  TaskStepModel({
    required this.id,
    required this.title,
    this.isCompleted = false,
  });

  final String id;
  final String title;
  final bool isCompleted;

  TaskStepModel copyWith({String? title, bool? isCompleted}) {
    return TaskStepModel(
      id: id,
      title: title ?? this.title,
      isCompleted: isCompleted ?? this.isCompleted,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'title': title,
    'isCompleted': isCompleted,
  };

  factory TaskStepModel.fromJson(Map<String, dynamic> json) {
    return TaskStepModel(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      isCompleted: json['isCompleted'] as bool? ?? false,
    );
  }
}
