import 'dart:convert';

import '../../domain/merge.dart';
import '../../domain/models/app_data.dart';
import '../storage/key_value_store.dart';
import 'webdav_client.dart';

const String kSyncBaseKey = 'eMemo_sync_base_v1';

class SyncResult {
  SyncResult._({
    required this.ok,
    this.data,
    this.conflicts = 0,
    this.message = '',
    this.syncedAt,
  });

  final bool ok;

  /// The merged snapshot that was uploaded (or the merged state to adopt when
  /// `ok` is true). Null on failure.
  final AppData? data;
  final int conflicts;
  final String message;
  final DateTime? syncedAt;

  factory SyncResult.success({
    required AppData data,
    required int conflicts,
    required DateTime syncedAt,
  }) {
    final conflictText = conflicts > 0 ? '，生成 $conflicts 个冲突副本' : '';
    return SyncResult._(
      ok: true,
      data: data,
      conflicts: conflicts,
      syncedAt: syncedAt,
      message: '同步完成$conflictText',
    );
  }

  factory SyncResult.failure(String message) =>
      SyncResult._(ok: false, message: message);
}

/// Coordinates a three-way merge with the WebDAV copy.
///
/// The last successfully uploaded snapshot is kept locally as the merge base.
/// Uploads use optimistic concurrency (`If-Match` / `If-None-Match`); on 412
/// the remote copy is fetched again and merged from the original inputs.
class SyncService {
  SyncService({
    required this._client,
    required this._store,
    this.maxAttempts = 3,
  });

  final WebDavClient _client;
  final KeyValueStore _store;
  final int maxAttempts;

  Future<AppData?> loadBase() async {
    final raw = await _store.read(kSyncBaseKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return AppData.fromJson(Map<String, dynamic>.from(decoded));
    } on FormatException {
      return null;
    }
  }

  Future<void> _saveBase(AppData data) async {
    await _store.write(kSyncBaseKey, jsonEncode(data.toJson()));
  }

  Future<void> clearBase() => _store.remove(kSyncBaseKey);

  Future<SyncResult> synchronize({
    required AppData local,
    DateTime? clock,
    bool forceOverwriteRemote = false,
  }) async {
    final now = (clock ?? DateTime.now()).toLocal();
    try {
      final savedBase = await loadBase();
      var attempts = 0;

      while (true) {
        attempts++;
        final remote = await _client.download();
        final remoteDoc = remote.document;

        // If the remote file vanished, do not interpret it as "remote deleted
        // everything": treat it as a fresh file and upload the local state.
        final base = remoteDoc == null
            ? AppData.empty()
            : (savedBase ?? AppData.empty());
        final AppData merged;
        final int conflicts;
        if (forceOverwriteRemote) {
          merged = local;
          conflicts = 0;
        } else {
          final result = mergeSnapshots(
            base: base,
            local: local,
            remote: remoteDoc ?? AppData.empty(),
          );
          merged = result.data;
          conflicts = result.conflicts;
        }

        try {
          final encoded = jsonEncode(merged.toJson());
          await _client.upload(
            encoded,
            etag: remote.etag,
            ifNoneMatch: remoteDoc == null,
          );
          await _saveBase(merged);
          return SyncResult.success(
            data: merged,
            conflicts: conflicts,
            syncedAt: now,
          );
        } on WebDavPreconditionException {
          if (attempts >= maxAttempts) {
            return SyncResult.failure('云端文件持续被其他设备修改，请稍后重试。');
          }
          // Loop: refetch remote and recompute from original local + base.
        }
      }
    } on WebDavException catch (error) {
      return SyncResult.failure(error.message);
    } catch (error) {
      return SyncResult.failure('同步失败：$error');
    }
  }
}
