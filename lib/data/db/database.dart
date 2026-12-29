import 'package:drift/drift.dart';

import 'connection.dart';
import 'tables.dart';

part 'database.g.dart';

/// Table names in export order (spec 9). Keep in sync with [AppDatabase].
const kSyncedTables = [
  'habits',
  'habit_entries',
  'tasks',
  'subjects',
  'study_sessions',
  'exam_targets',
  'attendance_days',
  'settings',
  'rank_snapshots',
  'measurements',
];

@DriftDatabase(
  tables: [
    Habits,
    HabitEntries,
    Tasks,
    Subjects,
    StudySessions,
    ExamTargets,
    AttendanceDays,
    Settings,
    RankSnapshots,
    Measurements,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// In-memory database for tests.
  AppDatabase.memory() : super(openMemoryConnection());

  /// Bump on every schema change and add a step to [migration].
  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _createIndexes();
    },
    onUpgrade: (m, from, to) async {
      // Run each step in order so any old version can reach `to`.
      for (var v = from; v < to; v++) {
        switch (v) {
          case 1:
            await m.addColumn(habits, habits.reminderExtra);
            await m.addColumn(tasks, tasks.reminderExtra);
          case 2:
            await m.addColumn(habits, habits.endDate);
            await m.addColumn(tasks, tasks.skipped);
            await m.createTable(measurements);
          default:
            break;
        }
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  /// WIPE DATA: hard-deletes every habit, entry, task, subject, session,
  /// target, attendance day, rank snapshot and logged number. The settings table (and with
  /// it the device id) is kept; reset settings separately.
  Future<void> wipeUserData() => transaction(() async {
    for (final t in allTables) {
      if (t == settings) continue;
      await delete(t).go();
    }
  });

  Future<void> _createIndexes() async {
    for (final s in [
      'CREATE INDEX IF NOT EXISTS idx_entries_date ON habit_entries(local_date)',
      'CREATE INDEX IF NOT EXISTS idx_tasks_date ON tasks(local_date)',
      'CREATE INDEX IF NOT EXISTS idx_sessions_date ON study_sessions(local_date)',
    ]) {
      await customStatement(s);
    }
  }

  /// Opens (or creates) the on-device database (SQLite on native, IndexedDB
  /// WASM SQLite on web).
  static AppDatabase open() => AppDatabase(openPersistentConnection());
}
