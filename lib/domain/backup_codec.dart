import 'dart:convert';

import 'date_values.dart';
import 'models/app_data.dart';

/// JSON backup envelope used for user-facing export/import.
///
/// The WebDAV sync payload is the plain [AppData] document; backups wrap it in
/// an envelope with format metadata so imports can reject unrelated JSON files.
class BackupCodec {
  static const String format = 'eMemo-backup';
  static const int formatVersion = 1;

  static String encode(AppData data, {DateTime? exportedAt}) {
    final payload = <String, dynamic>{
      'format': format,
      'formatVersion': formatVersion,
      'exportedAt': encodeInstant((exportedAt ?? DateTime.now()).toLocal()),
      'data': data.toJson(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  static AppData decode(String source) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      throw const FormatException('文件不是有效的 JSON。');
    }
    if (decoded is! Map) {
      throw const FormatException('备份文件顶层必须是 JSON 对象。');
    }
    final root = Map<String, dynamic>.from(decoded);

    Map<String, dynamic> dataMap;
    if (root['format'] != null) {
      if (root['format'] != format) {
        throw const FormatException('不是 eMemo 备份文件。');
      }
      final version = (root['formatVersion'] as num?)?.toInt();
      if (version == null || version < 1) {
        throw const FormatException('备份文件缺少有效的格式版本。');
      }
      if (version > formatVersion) {
        throw const FormatException('该备份由更新版本的 eMemo 创建，当前版本无法读取。');
      }
      final data = root['data'];
      if (data is! Map) {
        throw const FormatException('备份文件缺少 data 数据。');
      }
      dataMap = Map<String, dynamic>.from(data);
    } else if (root.containsKey('lists') ||
        root.containsKey('tasks') ||
        root.containsKey('memos')) {
      // Accept a raw sync document as a convenience.
      dataMap = root;
    } else {
      throw const FormatException('不是有效的 eMemo 备份文件。');
    }

    final schema = (dataMap['schemaVersion'] as num?)?.toInt() ?? 1;
    if (schema > AppData.currentSchemaVersion) {
      throw const FormatException('该备份的数据版本高于当前应用版本，无法导入。');
    }
    for (final key in const <String>['lists', 'tasks', 'memos']) {
      final value = dataMap[key];
      if (value != null && value is! List) {
        throw FormatException('备份文件中的 $key 字段格式无效。');
      }
    }
    return AppData.fromJson(dataMap);
  }

  static String fileName({DateTime? clock}) {
    final now = (clock ?? DateTime.now()).toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return 'eMemo-backup-${now.year}${two(now.month)}${two(now.day)}-'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}.json';
  }
}
