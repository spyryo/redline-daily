import 'dart:convert';

import 'package:drift/drift.dart';

import '../domain/dates.dart';
import 'db/database.dart';
import 'drift_repositories.dart' show kLocalSettingPrefix;
import 'plan_imports.dart';
import 'sync.dart';

/// Thrown for files that are not a REDLINE DAILY export, or that come from
/// a newer schema.
class BackupFormatException implements Exception {
  BackupFormatException(this.message);
  final String message;
  @override
  String toString() => 'BackupFormatException: $message';
}

class ImportResult {
  const ImportResult(this.inserted, this.updated, this.skipped);
  final int inserted, updated, skipped;
}

/// JSON export and import of the whole database (spec 9). Tombstones are
/// included, so an export is a faithful copy. Import merges with the same
/// last-write-wins rule that sync will use ([incomingWins]), so importing
/// an old backup never overwrites newer local changes.
class BackupService {
  BackupService(this.db, this.clock);
  final AppDatabase db;
  final Clock clock;

  static const format = 'redline-daily';

  /// Natural unique keys besides `id`, used to match rows across devices.
  static const _naturalKeys = <String, List<String>>{
    'habit_entries': ['habit_id', 'local_date'],
    'attendance_days': ['local_date'],
    'rank_snapshots': ['local_date'],
    'measurements': ['metric', 'local_date'],
  };

  Future<Map<String, Object?>> exportMap() async {
    final tables = <String, Object?>{};
    for (final t in kSyncedTables) {
      final rows = await db.customSelect('SELECT * FROM $t ORDER BY id').get();
      tables[t] = [
        for (final r in rows)
          if (!(t == 'settings' &&
              (r.data['id'] as String).startsWith(kLocalSettingPrefix)))
            r.data,
      ];
    }
    return {
      'format': format,
      'schemaVersion': db.schemaVersion,
      'exportedAtUtc': clock.nowUtcMs(),
      'tables': tables,
    };
  }

  Future<String> exportJson() async =>
      const JsonEncoder.withIndent(' ').convert(await exportMap());

  /// Minified JSON for compact cloud sync (no whitespace).
  Future<String> exportCompactJson() async => jsonEncode(await exportMap());

  /// [byUser]: a file the user picked, not a sync. If it is a plan that was
  /// removed here before, picking it again brings the plan back.
  Future<ImportResult> importJson(String json, {bool byUser = false}) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } on FormatException {
      throw BackupFormatException('NOT JSON');
    }
    if (decoded is! Map || decoded['format'] != format) {
      throw BackupFormatException('NOT A REDLINE DAILY EXPORT');
    }
    final v = decoded['schemaVersion'];
    if (v is! int || v > db.schemaVersion) {
      throw BackupFormatException('EXPORT IS FROM A NEWER VERSION');
    }
    final tables = decoded['tables'];
    if (tables is! Map) throw BackupFormatException('NO TABLES');

    final revive = byUser && await PlanImports(db, clock).isRemoved(tables);
    final label = byUser ? PlanImports.stampFor(decoded) : null;
    final now = clock.nowUtcMs();
    var inserted = 0, updated = 0, skipped = 0;
    await db.transaction(() async {
      for (final t in kSyncedTables) {
        final rows = tables[t];
        if (rows is! List) continue;
        final cols = await _columns(t);
        for (final raw in rows) {
          if (raw is! Map) continue;
          final row = {
            for (final e in raw.entries)
              if (cols.contains(e.key)) e.key as String: e.value,
          };
          final id = row['id'];
          if (id is! String || row['updated_at'] is! int) {
            skipped++;
            continue;
          }
          if (t == 'settings' && id.startsWith(kLocalSettingPrefix)) {
            skipped++;
            continue;
          }
          final local = await _findLocal(t, row);
          final gone =
              revive &&
              row['deleted_at'] == null &&
              local?['deleted_at'] != null;
          if (gone) row['updated_at'] = now;
          if (label != null) row['device_id'] = label;
          final incoming = RecordVersion(
            updatedAt: row['updated_at'] as int,
            deletedAt: row['deleted_at'] as int?,
          );
          final localV = local == null
              ? null
              : RecordVersion(
                  updatedAt: local['updated_at'] as int,
                  deletedAt: local['deleted_at'] as int?,
                );
          if (!gone && !incomingWins(localV, incoming)) {
            skipped++;
            continue;
          }
          // REPLACE also removes a local row that shares the natural key
          // under a different id, which is exactly the merge we want.
          // Columns the sender's older version does not have keep their value.
          for (final k in cols) {
            if (local != null && !row.containsKey(k)) row[k] = local[k];
          }
          final keys = row.keys.toList();
          await db.customInsert(
            'INSERT OR REPLACE INTO $t (${keys.join(', ')}) '
            'VALUES (${List.filled(keys.length, '?').join(', ')})',
            variables: [for (final k in keys) _variable(row[k])],
            updates: {db.allTables.firstWhere((x) => x.actualTableName == t)},
          );
          local == null ? inserted++ : updated++;
        }
      }
    });
    return ImportResult(inserted, updated, skipped);
  }

  Future<Set<String>> _columns(String table) async {
    final rows = await db.customSelect('PRAGMA table_info($table)').get();
    return {for (final r in rows) r.read<String>('name')};
  }

  Future<Map<String, Object?>?> _findLocal(
    String t,
    Map<String, Object?> row,
  ) async {
    final byId = await db
        .customSelect(
          'SELECT * FROM $t WHERE id = ?',
          variables: [Variable.withString(row['id'] as String)],
        )
        .getSingleOrNull();
    if (byId != null) return byId.data;
    final nk = _naturalKeys[t];
    if (nk == null || nk.any((k) => row[k] == null)) return null;
    final byKey = await db
        .customSelect(
          'SELECT * FROM $t WHERE '
          '${nk.map((k) => '$k = ?').join(' AND ')}',
          variables: [for (final k in nk) _variable(row[k])],
        )
        .getSingleOrNull();
    return byKey?.data;
  }

  static Variable<Object> _variable(Object? v) => switch (v) {
    null => const Variable(null),
    final int i => Variable.withInt(i),
    final double d => Variable.withReal(d),
    final bool b => Variable.withBool(b),
    final String s => Variable.withString(s),
    _ => Variable.withString(jsonEncode(v)),
  };
}
