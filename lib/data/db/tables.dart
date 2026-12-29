import 'package:drift/drift.dart';

/// Columns every synced table carries (spec 9): UUID v4 string key,
/// created/updated (UTC ms), soft-delete tombstone and origin device.
mixin SyncColumns on Table {
  TextColumn get id => text()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();
  TextColumn get deviceId => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('HabitRow')
class Habits extends Table with SyncColumns {
  TextColumn get name => text()();
  TextColumn get note => text().nullable()();

  /// Token name from the palette (e.g. `primary`, `info`), never a hex.
  TextColumn get accent => text().withDefault(const Constant('primary'))();
  TextColumn get icon => text().withDefault(const Constant('check'))();

  /// RepeatRule encoded as JSON (see domain/repeat_rule.dart in Stage 4).
  TextColumn get repeat => text()();

  /// check | count | timed
  TextColumn get goalType => text()();

  /// Count N per day, or minutes per day for timed goals. 1 for check.
  IntColumn get goalTarget => integer().withDefault(const Constant(1))();
  TextColumn get startDate => text()(); // yyyy-MM-dd

  /// Last day the habit is due, or null for no end (schema v3).
  TextColumn get endDate => text().nullable()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();

  /// Minutes after local midnight, or null for no reminder.
  IntColumn get reminderMinute => integer().nullable()();

  /// More reminder times as comma-separated minutes (schema v2).
  TextColumn get reminderExtra => text().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

@DataClassName('HabitEntryRow')
class HabitEntries extends Table with SyncColumns {
  TextColumn get habitId => text()();
  TextColumn get localDate => text()(); // yyyy-MM-dd bucket
  /// Count value, or seconds for timed goals, or 1 for a check.
  IntColumn get value => integer().withDefault(const Constant(0))();
  BoolColumn get completed => boolean().withDefault(const Constant(false))();
  IntColumn get atUtc => integer()();

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {habitId, localDate},
  ];
}

@DataClassName('TaskRow')
class Tasks extends Table with SyncColumns {
  TextColumn get title => text()();
  TextColumn get note => text().nullable()();
  TextColumn get localDate => text().nullable()(); // null = inbox
  IntColumn get startMinute => integer().nullable()();
  IntColumn get endMinute => integer().nullable()();
  IntColumn get priority => integer().withDefault(const Constant(2))();
  BoolColumn get done => boolean().withDefault(const Constant(false))();
  IntColumn get doneAtUtc => integer().nullable()();

  /// Deliberately not done: out of the way, but still on record (schema v3).
  BoolColumn get skipped => boolean().withDefault(const Constant(false))();
  TextColumn get subjectId => text().nullable()();
  TextColumn get repeat => text().nullable()();
  IntColumn get reminderMinute => integer().nullable()();
  TextColumn get reminderExtra => text().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

@DataClassName('SubjectRow')
class Subjects extends Table with SyncColumns {
  TextColumn get name => text()();
  TextColumn get accent => text().withDefault(const Constant('info'))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

@DataClassName('StudySessionRow')
class StudySessions extends Table with SyncColumns {
  TextColumn get subjectId => text()();

  /// pomodoro | stopwatch
  TextColumn get mode => text()();
  IntColumn get startUtc => integer()();
  IntColumn get endUtc => integer().nullable()();

  /// Total focused time in ms (pauses excluded). Timestamp-based timing.
  IntColumn get accumulatedMs => integer().withDefault(const Constant(0))();
  TextColumn get localDate => text()(); // bucket = local day of start
}

@DataClassName('ExamTargetRow')
class ExamTargets extends Table with SyncColumns {
  TextColumn get name => text()();
  IntColumn get targetUtc => integer()();
  TextColumn get note => text().nullable()();
}

@DataClassName('AttendanceDayRow')
class AttendanceDays extends Table with SyncColumns {
  TextColumn get localDate => text()();

  /// present | absent | excused | holiday
  TextColumn get status => text()();

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {localDate},
  ];
}

/// Key-value settings. `id` is the setting key; `value` is JSON.
@DataClassName('SettingRow')
class Settings extends Table with SyncColumns {
  TextColumn get value => text()();
}

@DataClassName('RankSnapshotRow')
class RankSnapshots extends Table with SyncColumns {
  TextColumn get localDate => text()();
  RealColumn get score => real()();
  TextColumn get rank => text()();

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {localDate},
  ];
}

/// One number per metric per day: sleep, weight, effort... (schema v3).
/// `metric` is a name from domain/metrics.dart.
@DataClassName('MeasurementRow')
class Measurements extends Table with SyncColumns {
  TextColumn get metric => text()();
  TextColumn get localDate => text()();
  RealColumn get value => real()();

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {metric, localDate},
  ];
}
