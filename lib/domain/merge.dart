import 'dart:convert';
import 'dart:math' as math;

import 'date_values.dart';
import 'models/app_data.dart';

/// Result of a three-way merge between the last synced snapshot (`base`), the
/// local device and the remote WebDAV copy.
class SnapshotMergeResult {
  SnapshotMergeResult({required this.data, required this.conflicts});
  final AppData data;

  /// Number of new conflict copies created by this merge.
  final int conflicts;
}

class _CollectionSpec {
  const _CollectionSpec(this.key, this.titleKey);
  final String key;
  final String titleKey;
}

const List<_CollectionSpec> _collections = <_CollectionSpec>[
  _CollectionSpec('lists', 'name'),
  _CollectionSpec('tasks', 'title'),
  _CollectionSpec('memos', 'title'),
];

/// Record-level three-way merge.
///
/// Rules:
/// * Only one side changed since `base` -> take that side (including deletes).
/// * Both sides modified the same live record -> newer `updatedAt` wins and the
///   losing version is preserved as a deterministic conflict copy.
/// * Any delete/tombstone beats a concurrent modification, so a deleted record
///   can never be resurrected by another device.
/// * Output ordering and conflict-copy ids are deterministic, so both devices
///   independently computing the merge reach byte-identical data.
SnapshotMergeResult mergeSnapshots({
  required AppData base,
  required AppData local,
  required AppData remote,
}) {
  final baseDoc = base.toJson();
  final localDoc = local.toJson();
  final remoteDoc = remote.toJson();
  var conflicts = 0;
  final merged = <String, dynamic>{
    'schemaVersion': AppData.currentSchemaVersion,
  };

  final versions = <int>[
    AppData.currentSchemaVersion,
    (baseDoc['schemaVersion'] as num?)?.toInt() ?? 1,
    (localDoc['schemaVersion'] as num?)?.toInt() ?? 1,
    (remoteDoc['schemaVersion'] as num?)?.toInt() ?? 1,
  ];
  merged['schemaVersion'] = versions.reduce(math.max);

  for (final spec in _collections) {
    final result = _mergeCollection(
      spec: spec,
      base: _readList(baseDoc[spec.key]),
      local: _readList(localDoc[spec.key]),
      remote: _readList(remoteDoc[spec.key]),
    );
    merged[spec.key] = result.records;
    conflicts += result.conflicts;
  }

  return SnapshotMergeResult(
    data: AppData.fromJson(_deepCopyMap(merged)),
    conflicts: conflicts,
  );
}

class _MergedCollection {
  const _MergedCollection(this.records, this.conflicts);
  final List<Map<String, dynamic>> records;
  final int conflicts;
}

_MergedCollection _mergeCollection({
  required _CollectionSpec spec,
  required List<Map<String, dynamic>> base,
  required List<Map<String, dynamic>> local,
  required List<Map<String, dynamic>> remote,
}) {
  final baseById = _indexById(base);
  final localById = _indexById(local);
  final remoteById = _indexById(remote);
  final allIds = <String>{
    ...baseById.keys,
    ...localById.keys,
    ...remoteById.keys,
  }.toList()..sort();

  final output = <String, Map<String, dynamic>>{};
  var conflicts = 0;

  for (final id in allIds) {
    final b = baseById[id];
    final l = localById[id];
    final r = remoteById[id];

    // Tombstone dominance: deletion is permanent and can never be undone by a
    // stale or concurrent live version on another device. This also prevents a
    // device that missed the deletion from later "resurrecting" the record.
    final tombstone = _newestTombstone(<Map<String, dynamic>?>[b, l, r]);
    if (tombstone != null) {
      output[id] = _deepCopyMap(tombstone);
      continue;
    }

    if (_jsonEquals(l, r)) {
      if (l != null) output[id] = _deepCopyMap(l);
      continue;
    }

    final localChanged = !_jsonEquals(l, b);
    final remoteChanged = !_jsonEquals(r, b);

    if (!localChanged) {
      if (r != null) output[id] = _deepCopyMap(r);
      continue;
    }
    if (!remoteChanged) {
      if (l != null) output[id] = _deepCopyMap(l);
      continue;
    }

    // Both sides changed the same live record: newer wins, older becomes a
    // conflict copy.
    final localMs = _updatedMillis(l);
    final remoteMs = _updatedMillis(r);
    Map<String, dynamic> winner;
    Map<String, dynamic> loser;
    if (localMs > remoteMs) {
      winner = l!;
      loser = r!;
    } else if (remoteMs > localMs) {
      winner = r!;
      loser = l!;
    } else {
      // Same timestamp: choose deterministically using canonical JSON.
      final localCanonical = _canonicalJson(l);
      final remoteCanonical = _canonicalJson(r);
      if (localCanonical.compareTo(remoteCanonical) >= 0) {
        winner = l!;
        loser = r!;
      } else {
        winner = r!;
        loser = l!;
      }
    }

    output[id] = _deepCopyMap(winner);

    final stampMs = math.max(localMs, remoteMs) + 1;
    // Use sorted timestamps so swapping local/remote yields the same copy id.
    final olderMs = math.min(localMs, remoteMs);
    final newerMs = math.max(localMs, remoteMs);
    final baseCopyId = '${id}__conflict__${olderMs}_$newerMs';
    var copyId = baseCopyId;
    var suffix = 2;
    while (allIds.contains(copyId) || output.containsKey(copyId)) {
      copyId = '${baseCopyId}_$suffix';
      suffix++;
    }
    final copy = _deepCopyMap(loser);
    copy['id'] = copyId;
    final loserTitle = (loser[spec.titleKey] as String? ?? '').trim();
    copy[spec.titleKey] = loserTitle.isEmpty ? '冲突副本' : '$loserTitle（冲突副本）';
    copy['deletedAt'] = null;
    copy['updatedAt'] = DateTime.fromMillisecondsSinceEpoch(
      stampMs,
      isUtc: true,
    ).toIso8601String();
    output[copyId] = copy;
    conflicts++;
  }

  final records = output.values.toList()
    ..sort((a, b) => (a['id'] as String).compareTo(b['id'] as String));
  return _MergedCollection(records, conflicts);
}

/// Returns the newest tombstone among [records], or null when every present
/// record is alive / absent. Ties are broken canonically for convergence.
Map<String, dynamic>? _newestTombstone(List<Map<String, dynamic>?> records) {
  Map<String, dynamic>? chosen;
  for (final record in records) {
    if (record == null || record['deletedAt'] == null) continue;
    if (chosen == null) {
      chosen = record;
      continue;
    }
    final recordMs = _updatedMillis(record);
    final chosenMs = _updatedMillis(chosen);
    if (recordMs > chosenMs ||
        (recordMs == chosenMs &&
            _canonicalJson(record).compareTo(_canonicalJson(chosen)) >= 0)) {
      chosen = record;
    }
  }
  return chosen;
}

int _updatedMillis(Map<String, dynamic>? record) {
  return decodeInstant(record?['updatedAt'])?.millisecondsSinceEpoch ?? 0;
}

List<Map<String, dynamic>> _readList(Object? value) {
  if (value is! List) return const <Map<String, dynamic>>[];
  return value
      .whereType<Map>()
      .map((item) => Map<String, dynamic>.from(item))
      .toList(growable: false);
}

Map<String, Map<String, dynamic>> _indexById(
  List<Map<String, dynamic>> records,
) {
  final result = <String, Map<String, dynamic>>{};
  for (final record in records) {
    final id = record['id'];
    if (id is String && id.isNotEmpty) {
      result[id] = record;
    }
  }
  return result;
}

Map<String, dynamic> _deepCopyMap(Map<dynamic, dynamic> value) {
  return (jsonDecode(jsonEncode(value)) as Map).cast<String, dynamic>();
}

String _canonicalJson(Object? value) {
  return jsonEncode(_canonicalize(value));
}

Object? _canonicalize(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((key) => key.toString()).toList()..sort();
    return <String, dynamic>{
      for (final key in keys) key: _canonicalize(value[key]),
    };
  }
  if (value is List) {
    return value.map(_canonicalize).toList(growable: false);
  }
  return value;
}

bool _jsonEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || !_jsonEquals(a[key], b[key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_jsonEquals(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is num && b is num) return a == b;
  return a == b;
}

/// Merge-imports records from a backup into existing local data.
///
/// Only live (non-tombstoned) incoming records are imported. Existing records
/// are never overwritten: identical ids are skipped, and a differing record
/// becomes a new "导入副本" with a fresh id. Imported/new records get `now` as
/// their `updatedAt` so the next sync treats them as intentional local edits.
class ImportMergeResult {
  ImportMergeResult({
    required this.data,
    required this.added,
    required this.conflicts,
    required this.skipped,
  });

  final AppData data;
  final int added;
  final int conflicts;
  final int skipped;

  int get changed => added + conflicts;
}

ImportMergeResult mergeImportedData({
  required AppData local,
  required AppData incoming,
  required DateTime now,
  required String Function() newId,
}) {
  final localDoc = local.toJson();
  final incomingDoc = incoming.toJson();
  final output = <String, List<Map<String, dynamic>>>{};
  var added = 0;
  var conflicts = 0;
  var skipped = 0;

  Set<String> activeListIds() {
    return output['lists']!
        .where((record) => record['deletedAt'] == null)
        .map((record) => record['id'] as String)
        .toSet();
  }

  for (final spec in _collections) {
    final existing = _readList(localDoc[spec.key]);
    final incomingRecords = _readList(incomingDoc[spec.key]);
    final byId = <String, Map<String, dynamic>>{};
    for (final record in existing) {
      final id = record['id'];
      if (id is String) byId[id] = record;
    }
    final records = existing.map(_deepCopyMap).toList();

    for (final raw in incomingRecords) {
      final record = _deepCopyMap(raw);
      final id = record['id'];
      if (id is! String || id.isEmpty) continue;
      if (record['deletedAt'] != null) {
        // Imported tombstones never delete data that already exists locally.
        skipped++;
        continue;
      }
      final existingRecord = byId[id];
      if (existingRecord == null) {
        record['updatedAt'] = encodeInstant(now);
        if (spec.key == 'tasks') {
          final listId = record['listId'];
          var validList = listId is String && activeListIds().contains(listId);
          if (!validList) {
            if (activeListIds().isEmpty) {
              final inboxId = newId();
              final inbox = <String, dynamic>{
                'id': inboxId,
                'name': kDefaultInboxName,
                'colorValue': 0xFF2564CF,
                'createdAt': encodeInstant(now),
                'updatedAt': encodeInstant(now),
                'deletedAt': null,
              };
              output['lists']!.add(inbox);
              validList = true;
            }
            record['listId'] = activeListIds().first;
          }
        }
        records.add(record);
        byId[id] = record;
        added++;
        continue;
      }
      if (existingRecord['deletedAt'] == null &&
          _jsonEquals(existingRecord, raw)) {
        skipped++;
        continue;
      }
      // id collision with different content (or a local tombstone): keep the
      // local record untouched and import the incoming one as a new copy.
      final copy = _deepCopyMap(record);
      var copyId = newId();
      while (byId.containsKey(copyId)) {
        copyId = newId();
      }
      copy['id'] = copyId;
      final title = (copy[spec.titleKey] as String? ?? '').trim();
      copy[spec.titleKey] = title.isEmpty ? '导入副本' : '$title（导入副本）';
      copy['updatedAt'] = encodeInstant(now);
      copy['deletedAt'] = null;
      if (spec.key == 'tasks') {
        final listId = copy['listId'];
        final known = listId is String && activeListIds().contains(listId);
        if (!known && activeListIds().isNotEmpty) {
          copy['listId'] = activeListIds().first;
        }
      }
      records.add(copy);
      byId[copyId] = copy;
      conflicts++;
    }
    output[spec.key] = records;
  }

  final resultDoc = <String, dynamic>{
    'schemaVersion': AppData.currentSchemaVersion,
    'lists': output['lists']!,
    'tasks': output['tasks']!,
    'memos': output['memos']!,
  };
  return ImportMergeResult(
    data: AppData.fromJson(resultDoc),
    added: added,
    conflicts: conflicts,
    skipped: skipped,
  );
}
