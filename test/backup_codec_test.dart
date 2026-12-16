import 'dart:convert';

import 'package:ememo/domain/backup_codec.dart';
import 'package:ememo/domain/models/app_data.dart';
import 'package:ememo/domain/models/memo.dart';
import 'package:ememo/domain/models/task.dart';
import 'package:ememo/domain/models/task_list.dart';
import 'package:ememo/domain/models/task_step.dart';
import 'package:flutter_test/flutter_test.dart';

AppData _sampleData() {
  final created = DateTime.utc(2026, 1, 2, 8, 30);
  final list = TaskListModel(
    id: 'list',
    name: '工作',
    colorValue: 0xFF2564CF,
    createdAt: created,
    updatedAt: created,
  );
  final task = TaskModel(
    id: 'task',
    listId: 'list',
    title: '写周报',
    notes: '包含本周进展',
    dueDate: DateTime(2026, 1, 5),
    reminderAt: DateTime.utc(2026, 1, 5, 1),
    isImportant: true,
    steps: [TaskStepModel(id: 's1', title: '收集数据', isCompleted: true)],
    createdAt: created,
    updatedAt: created,
    inMyDay: true,
    myDayAddedAt: created,
  );
  final memo = MemoModel(
    id: 'memo',
    title: '长期记忆',
    body: '## 资料\n- 第一条',
    tags: const ['资料', '长期'],
    category: '工作',
    isPinned: true,
    linkedTaskIds: const ['task'],
    createdAt: created,
    updatedAt: created,
  );
  return AppData(lists: [list], tasks: [task], memos: [memo]);
}

void main() {
  test('backup envelope round-trips all data', () {
    final original = _sampleData();
    final encoded = BackupCodec.encode(
      original,
      exportedAt: DateTime.utc(2026, 2, 1),
    );
    final root = jsonDecode(encoded) as Map<String, dynamic>;
    expect(root['format'], BackupCodec.format);
    expect(root['formatVersion'], BackupCodec.formatVersion);
    expect(root['exportedAt'], isNotNull);
    expect((root['data'] as Map).containsKey('tasks'), isTrue);

    final decoded = BackupCodec.decode(encoded);
    expect(jsonEncode(decoded.toJson()), jsonEncode(original.toJson()));
  });

  test('backup file name is timestamped and ends with .json', () {
    final name = BackupCodec.fileName(clock: DateTime(2026, 2, 3, 4, 5, 6));
    expect(name, 'eMemo-backup-20260203-040506.json');
  });

  test('raw sync document without envelope is accepted', () {
    final data = _sampleData();
    final decoded = BackupCodec.decode(jsonEncode(data.toJson()));
    expect(decoded.tasks.single.title, '写周报');
    expect(decoded.memos.single.linkedTaskIds, ['task']);
  });

  test('rejects invalid JSON, unrelated documents and future versions', () {
    expect(() => BackupCodec.decode('not json'), throwsFormatException);
    expect(() => BackupCodec.decode('[]'), throwsFormatException);
    expect(
      () => BackupCodec.decode('{"hello":"world"}'),
      throwsFormatException,
    );
    expect(
      () =>
          BackupCodec.decode('{"format":"other","formatVersion":1,"data":{}}'),
      throwsFormatException,
    );
    expect(
      () => BackupCodec.decode(
        jsonEncode({
          'format': BackupCodec.format,
          'formatVersion': BackupCodec.formatVersion + 1,
          'data': AppData.empty().toJson(),
        }),
      ),
      throwsFormatException,
    );
    expect(
      () => BackupCodec.decode(
        jsonEncode({
          'format': BackupCodec.format,
          'formatVersion': 1,
          'data': {
            'schemaVersion': AppData.currentSchemaVersion + 1,
            'lists': <Object>[],
            'tasks': <Object>[],
            'memos': <Object>[],
          },
        }),
      ),
      throwsFormatException,
    );
    expect(
      () => BackupCodec.decode(
        jsonEncode({
          'format': BackupCodec.format,
          'formatVersion': 1,
          'data': {'schemaVersion': 1, 'lists': 'bad'},
        }),
      ),
      throwsFormatException,
    );
  });
}
