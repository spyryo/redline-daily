/// Repository interfaces (spec 9). All database access goes through these;
/// the UI never touches Drift. Deletes are soft (tombstones).
library;

import '../domain/dates.dart';
import 'models.dart';

abstract interface class HabitRepository {
  Stream<List<Habit>> watchHabits({bool archived = false});
  Future<Habit?> getHabit(String id);

  /// Inserts when `habit.id` is null, otherwise updates. Returns the id.
  Future<String> saveHabit(Habit habit);
  Future<void> setArchived(String id, bool archived);

  /// Tombstones the habit and all its entries.
  Future<void> deleteHabit(String id);

  /// Undoes [deleteHabit]: revives the habit and the entries that were
  /// deleted with it.
  Future<void> restoreHabit(String id);

  /// Entries for all live habits in `[from, to]` inclusive.
  Stream<List<HabitEntry>> watchEntries(LocalDate from, LocalDate to);
  Future<List<HabitEntry>> entriesFor(
    String habitId,
    LocalDate from,
    LocalDate to,
  );

  /// Creates or replaces the single entry of a habit on a day.
  Future<void> setEntry(
    String habitId,
    LocalDate date, {
    required int value,
    required bool completed,
  });
  Future<void> clearEntry(String habitId, LocalDate date);
}

abstract interface class PlannerRepository {
  Stream<List<PlannerTask>> watchRange(LocalDate from, LocalDate to);

  /// Unfinished tasks, not skipped, dated before [day] (the "carried over" group).
  Stream<List<PlannerTask>> watchCarriedOver(LocalDate day);
  Future<String> saveTask(PlannerTask task);
  Future<void> setDone(String id, bool done);

  /// Skips tasks or takes a skip back. A skipped task is not done.
  Future<void> setSkipped(Iterable<String> ids, bool skipped);
  Future<void> deleteTask(String id);

  /// Undoes [deleteTask].
  Future<void> restoreTask(String id);
}

abstract interface class AttendanceRepository {
  Stream<List<AttendanceDay>> watchRange(LocalDate from, LocalDate to);
  Future<List<AttendanceDay>> all();
  Future<void> setStatus(LocalDate date, AttendanceStatus status);
  Future<void> clear(LocalDate date);
}

abstract interface class StudyRepository {
  Stream<List<Subject>> watchSubjects();
  Future<String> saveSubject(Subject subject);
  Future<void> deleteSubject(String id);

  Stream<List<StudySession>> watchSessions(LocalDate from, LocalDate to);
  Future<String> saveSession(StudySession session);
  Future<void> deleteSession(String id);

  Stream<List<ExamTarget>> watchTargets();
  Future<String> saveTarget(ExamTarget target);
  Future<void> deleteTarget(String id);
}

abstract interface class RankRepository {
  Stream<List<RankSnapshot>> watchSnapshots(LocalDate from, LocalDate to);
  Future<void> putSnapshot(RankSnapshot snapshot);
}

abstract interface class MeasurementRepository {
  Stream<List<Measurement>> watchRange(LocalDate from, LocalDate to);

  /// Stores the day's number for a metric; null clears it.
  Future<void> put(String metric, LocalDate date, double? value);
}

abstract interface class SettingsRepository {
  /// Synced settings (exported and, later, synced).
  Future<String?> get(String key);
  Future<void> set(String key, String value);
  Stream<String?> watch(String key);

  /// This device's id. Stored locally, never exported or synced.
  Future<String> deviceId();
}
