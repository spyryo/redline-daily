import 'package:drift/drift.dart';

import '../domain/dates.dart';
import 'db/database.dart';

/// A plan that came in as a file: a set of habits, tasks and dates made by
/// someone (or something) else, as opposed to a backup of this app.
class ImportedPlan {
  const ImportedPlan({
    required this.key,
    required this.name,
    required this.habits,
    required this.tasks,
    required this.done,
    required this.targets,
    required this.lastDay,
    required this.endDate,
  });

  /// The `device_id` its rows came in with.
  final String key;
  final String name;
  final int habits, tasks, done, targets;

  /// Date of its last task.
  final LocalDate? lastDay;

  /// The end date all its habits share, if they do.
  final LocalDate? endDate;
}

/// Finds and removes imported plans.
///
/// Nothing extra is stored. A plan's rows carry the plan's name as their
/// `device_id` (a real device has a UUID there). Editing a row changes that,
/// but never its `created_at`, so rows are matched by the creation times the
/// plan's untouched rows still show. This also finds plans that were
/// imported by older versions, or on another synced device.
class PlanImports {
  PlanImports(this.db, this.clock);
  final AppDatabase db;
  final Clock clock;

  static const _tables = ['habits', 'tasks', 'exam_targets'];
  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  static bool isPlanKey(String deviceId) => !_uuid.hasMatch(deviceId);

  /// `race-plan-2027` -> `RACE PLAN 2027`.
  static String nameOf(String key) =>
      key.replaceAll(RegExp(r'[-_\s]+'), ' ').trim().toUpperCase();

  /// A backup carries the settings table; a plan does not. Plans whose rows
  /// pretend to come from a real device get a name of their own.
  static String? stampFor(Map<Object?, Object?> file) {
    final tables = file['tables'];
    if (tables is! Map || tables.containsKey('settings')) return null;
    final ids = <String>{};
    for (final t in _tables) {
      for (final r in tables[t] is List ? tables[t] as List : const []) {
        if (r is Map && r['device_id'] is String) ids.add(r['device_id']);
      }
    }
    if (ids.isEmpty || ids.any(isPlanKey)) return null;
    final name = file['name'];
    return name is String && name.trim().isNotEmpty && isPlanKey(name.trim())
        ? name.trim()
        : 'imported plan';
  }

  /// True when every row of the file is known here and deleted.
  Future<bool> isRemoved(Map<Object?, Object?> tables) async {
    if (tables.containsKey('settings')) return false;
    var found = false;
    for (final t in _tables) {
      final live = {
        for (final r
            in await db
                .customSelect('SELECT id FROM $t WHERE deleted_at IS NULL')
                .get())
          r.data['id'],
      };
      for (final r in tables[t] is List ? tables[t] as List : const []) {
        if (r is! Map) continue;
        if (live.contains(r['id'])) return false;
        found = true;
      }
    }
    return found;
  }

  static const _member =
      'created_at IN (SELECT created_at FROM habits WHERE device_id = ?1 '
      'UNION SELECT created_at FROM tasks WHERE device_id = ?1 '
      'UNION SELECT created_at FROM exam_targets WHERE device_id = ?1)';

  Stream<List<ImportedPlan>> watch() => db
      .customSelect(
        _tables
            .map(
              (t) =>
                  'SELECT DISTINCT device_id AS k FROM $t '
                  'WHERE deleted_at IS NULL',
            )
            .join(' UNION '),
        readsFrom: {db.habits, db.tasks, db.examTargets},
      )
      .watch()
      .asyncMap((rows) async {
        final keys = [
          for (final r in rows)
            if (isPlanKey(r.read<String>('k'))) r.read<String>('k'),
        ]..sort();
        return [for (final k in keys) await _describe(k)];
      });

  Future<ImportedPlan> _describe(String key) async {
    final r = await db
        .customSelect(
          'SELECT '
          '(SELECT COUNT(*) FROM habits WHERE deleted_at IS NULL AND $_member) AS h, '
          '(SELECT COUNT(*) FROM tasks WHERE deleted_at IS NULL AND $_member) AS t, '
          '(SELECT COUNT(*) FROM tasks WHERE deleted_at IS NULL AND done = 1 AND $_member) AS d, '
          '(SELECT COUNT(*) FROM exam_targets WHERE deleted_at IS NULL AND $_member) AS x, '
          '(SELECT MAX(local_date) FROM tasks WHERE deleted_at IS NULL AND $_member) AS last, '
          "(SELECT CASE WHEN COUNT(DISTINCT COALESCE(end_date, '')) = 1 "
          'THEN MAX(end_date) END FROM habits '
          'WHERE deleted_at IS NULL AND $_member) AS e',
          variables: [Variable.withString(key)],
        )
        .getSingle();
    LocalDate? date(String c) {
      final v = r.data[c];
      return v is String ? LocalDate.parse(v) : null;
    }

    return ImportedPlan(
      key: key,
      name: nameOf(key),
      habits: r.read<int>('h'),
      tasks: r.read<int>('t'),
      done: r.read<int>('d'),
      targets: r.read<int>('x'),
      lastDay: date('last'),
      endDate: date('e'),
    );
  }

  /// Removes the whole plan, ticks included. Returns what [restore] needs.
  Future<PlanRemoval> remove(String key) => db.transaction(() async {
    final at = clock.nowUtcMs();
    final ids = <String, List<String>>{};
    for (final t in _tables) {
      ids[t] = [
        for (final r
            in await db
                .customSelect(
                  'SELECT id FROM $t WHERE deleted_at IS NULL AND $_member',
                  variables: [Variable.withString(key)],
                )
                .get())
          r.read<String>('id'),
      ];
    }
    final habits = ids['habits']!;
    ids['habit_entries'] = [
      for (final h in habits)
        for (final r
            in await db
                .customSelect(
                  'SELECT id FROM habit_entries '
                  'WHERE deleted_at IS NULL AND habit_id = ?',
                  variables: [Variable.withString(h)],
                )
                .get())
          r.read<String>('id'),
    ];
    await _setDeleted(ids, at, at);
    return PlanRemoval._(ids);
  });

  Future<void> restore(PlanRemoval r) =>
      db.transaction(() => _setDeleted(r._ids, null, clock.nowUtcMs()));

  Future<void> _setDeleted(
    Map<String, List<String>> ids,
    int? deletedAt,
    int updatedAt,
  ) async {
    for (final e in ids.entries) {
      final table = db.allTables.firstWhere((t) => t.actualTableName == e.key);
      for (final id in e.value) {
        await db.customUpdate(
          'UPDATE ${e.key} SET deleted_at = ?, updated_at = ? WHERE id = ?',
          variables: [
            Variable(deletedAt),
            Variable.withInt(updatedAt),
            Variable.withString(id),
          ],
          updates: {table},
          updateKind: UpdateKind.update,
        );
      }
    }
  }

  /// Gives every habit of the plan the same last day; null means no end.
  Future<void> setEndDate(String key, LocalDate? end) => db.customUpdate(
    'UPDATE habits SET end_date = ?2, updated_at = ?3 '
    'WHERE deleted_at IS NULL AND $_member',
    variables: [
      Variable.withString(key),
      Variable(end?.key),
      Variable.withInt(clock.nowUtcMs()),
    ],
    updates: {db.habits},
    updateKind: UpdateKind.update,
  );
}

class PlanRemoval {
  const PlanRemoval._(this._ids);
  final Map<String, List<String>> _ids;
}
