import '../date_values.dart';

class MemoModel {
  MemoModel({
    required this.id,
    required this.title,
    required this.body,
    List<String> tags = const <String>[],
    this.category,
    this.isPinned = false,
    this.isArchived = false,
    List<String> linkedTaskIds = const <String>[],
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  }) : tags = List.unmodifiable(tags),
       linkedTaskIds = List.unmodifiable(linkedTaskIds);

  static const Object _unset = Object();

  final String id;
  final String title;
  final String body;
  final List<String> tags;
  final String? category;
  final bool isPinned;
  final bool isArchived;
  final List<String> linkedTaskIds;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  MemorySearchHit searchText(String query) {
    final normalized = query.trim().toLowerCase();
    final inTitle = title.toLowerCase().contains(normalized);
    final inBody = body.toLowerCase().contains(normalized);
    return MemorySearchHit(inTitle: inTitle, inBody: inBody);
  }

  MemoModel copyWith({
    String? title,
    String? body,
    List<String>? tags,
    Object? category = _unset,
    bool? isPinned,
    bool? isArchived,
    List<String>? linkedTaskIds,
    DateTime? updatedAt,
    Object? deletedAt = _unset,
  }) {
    return MemoModel(
      id: id,
      title: title ?? this.title,
      body: body ?? this.body,
      tags: tags ?? this.tags,
      category: identical(category, _unset)
          ? this.category
          : category as String?,
      isPinned: isPinned ?? this.isPinned,
      isArchived: isArchived ?? this.isArchived,
      linkedTaskIds: linkedTaskIds ?? this.linkedTaskIds,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: identical(deletedAt, _unset)
          ? this.deletedAt
          : deletedAt as DateTime?,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'title': title,
    'body': body,
    'tags': tags,
    'category': category,
    'isPinned': isPinned,
    'isArchived': isArchived,
    'linkedTaskIds': linkedTaskIds,
    'createdAt': encodeInstant(createdAt),
    'updatedAt': encodeInstant(updatedAt),
    'deletedAt': encodeInstant(deletedAt),
  };

  factory MemoModel.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    List<String> readStrings(Object? value) {
      if (value is! List) return const <String>[];
      return value.whereType<String>().toList(growable: false);
    }

    return MemoModel(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      tags: readStrings(json['tags']),
      category: (json['category'] as String?)?.trim().isEmpty == true
          ? null
          : (json['category'] as String?)?.trim(),
      isPinned: json['isPinned'] as bool? ?? false,
      isArchived: json['isArchived'] as bool? ?? false,
      linkedTaskIds: readStrings(json['linkedTaskIds']),
      createdAt: decodeInstant(json['createdAt']) ?? now,
      updatedAt: decodeInstant(json['updatedAt']) ?? now,
      deletedAt: decodeInstant(json['deletedAt']),
    );
  }
}

class MemorySearchHit {
  const MemorySearchHit({required this.inTitle, required this.inBody});
  final bool inTitle;
  final bool inBody;

  bool get matches => inTitle || inBody;
}
