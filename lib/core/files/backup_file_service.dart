import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

class PickedTextFile {
  const PickedTextFile({required this.name, required this.content});
  final String name;
  final String content;
}

/// Thin wrapper around the file picker so the rest of the app does not depend
/// on plugin details. Works on Windows, Android and Web.
class BackupFileService {
  Future<Uri?> saveBackup({
    required String fileName,
    required String json,
  }) async {
    final bytes = Uint8List.fromList(utf8.encode(json));
    return FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: 'application/json',
      dialogTitle: '导出 eMemo 备份',
    );
  }

  Future<PickedTextFile?> pickBackup() async {
    final file = await FilePicker.pickFile(
      dialogTitle: '选择 eMemo 备份文件',
      type: FileType.custom,
      allowedExtensions: const <String>['json'],
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    return PickedTextFile(name: file.name, content: utf8.decode(bytes));
  }
}
