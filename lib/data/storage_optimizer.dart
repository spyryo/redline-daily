import 'package:drift/drift.dart';

import '../domain/dates.dart';
import 'db/connection.dart';
import 'db/database.dart';
import 'repositories.dart';

const kLastCompactKey = 'local.storage.last_compact_utc';

/// Snapshot of local storage footprint.
class StorageStats {
  const StorageStats({
    required this.dbBytes,
    required this.activeRecords,
    required this.tombstoneRecords,
  });

  final int dbBytes;
  final int activeRecords;
  final int tombstoneRecords;

  String get formattedSize => formatBytes(dbBytes);
}

/// Summary returned after compacting local storage.
class CompactionResult {
  const CompactionResult({
    required this.tombstonesRemoved,
    required this.oldSnapshotsRemoved,
    required this.bytesBefore,
    required this.bytesAfter,
  });

  final int tombstonesRemoved;
  final int oldSnapshotsRemoved;
  final int bytesBefore;
  final int bytesAfter;

  int get bytesFreed => (bytesBefore - bytesAfter).clamp(0, 1 << 62);
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
  return '${(kb / 1024).toStringAsFixed(2)} MB';
}

/// Keeps offline storage small on desktop, phone, and web:
/// - Purges soft-delete tombstones immediately in offline-only mode (or after
///   [keepTombstoneDays] when cloud sync is enabled).
/// - Caps historical rank snapshots to [keepSnapshotDays].
/// - Reclaims SQLite pages and truncates WAL.
class StorageOptimizer {
  StorageOptimizer(this.db, this.clock, this.settings);

  final AppDatabase db;
  final Clock clock;
  final SettingsRepository settings;

  static const _userTables = [
    'habits',
    'habit_entries',
    'tasks',
    'subjects',
    'study_sessions',
    'exam_targets',
    'attendance_days',
    'rank_snapshots',
    'measurements',
  ];

  Future<int> _measureBytes() async {
    final disk = await measureDatabaseBytes();
    if (disk != null && disk > 0) return disk;
    try {
      final countRow = await db.customSelect('PRAGMA page_count').getSingle();
      final sizeRow = await db.customSelect('PRAGMA page_size').getSingle();
      final count = (countRow.data.values.first as num?)?.toInt() ?? 0;
      final size = (sizeRow.data.values.first as num?)?.toInt() ?? 4096;
      return count * size;
    } catch (_) {
      return 0;
    }
  }

  Future<StorageStats> inspect() async {
    var active = 0;
    var tombstones = 0;
    for (final t in _userTables) {
      final row = await db
          .customSelect(
            'SELECT '
            'SUM(CASE WHEN deleted_at IS NULL THEN 1 ELSE 0 END) AS a, '
            'SUM(CASE WHEN deleted_at IS NOT NULL THEN 1 ELSE 0 END) AS d '
            'FROM $t',
          )
          .getSingle();
      active += (row.data['a'] as num?)?.toInt() ?? 0;
      tombstones += (row.data['d'] as num?)?.toInt() ?? 0;
    }
    return StorageStats(
      dbBytes: await _measureBytes(),
      activeRecords: active,
      tombstoneRecords: tombstones,
    );
  }

  Future<CompactionResult> compact({
    required bool offlineOnly,
    int keepTombstoneDays = 30,
    int keepSnapshotDays = 365,
  }) async {
    final before = await _measureBytes();
    final nowMs = clock.nowUtcMs();
    final tombstoneCutoff = nowMs - keepTombstoneDays * 86400 * 1000;
    final snapshotCutoff = clock.today().addDays(-keepSnapshotDays).key;

    var tombstonesRemoved = 0;
    var oldSnapshotsRemoved = 0;

    await db.transaction(() async {
      for (final t in kSyncedTables) {
        final deleted = offlineOnly
            ? await db.customUpdate(
                'DELETE FROM $t WHERE deleted_at IS NOT NULL',
                updateKind: UpdateKind.delete,
              )
            : await db.customUpdate(
                'DELETE FROM $t WHERE deleted_at IS NOT NULL AND deleted_at < ?',
                variables: [Variable.withInt(tombstoneCutoff)],
                updateKind: UpdateKind.delete,
              );
        tombstonesRemoved += deleted;
      }

      oldSnapshotsRemoved = await db.customUpdate(
        'DELETE FROM rank_snapshots WHERE local_date < ?',
        variables: [Variable.withString(snapshotCutoff)],
        updateKind: UpdateKind.delete,
      );
    });

    await runNativeCompaction(db);
    await settings.set(kLastCompactKey, '$nowMs');

    final after = await _measureBytes();
    return CompactionResult(
      tombstonesRemoved: tombstonesRemoved,
      oldSnapshotsRemoved: oldSnapshotsRemoved,
      bytesBefore: before,
      bytesAfter: after,
    );
  }

  /// Runs a quiet compaction at most once every 7 days.
  Future<void> autoMaintainIfDue({required bool offlineOnly}) async {
    try {
      final raw = await settings.get(kLastCompactKey);
      final last = int.tryParse(raw ?? '') ?? 0;
      const sevenDaysMs = 7 * 86400 * 1000;
      if (clock.nowUtcMs() - last < sevenDaysMs) return;
      await compact(offlineOnly: offlineOnly);
    } catch (_) {
      // Best-effort maintenance; never block app startup.
    }
  }
}
