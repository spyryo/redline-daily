import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/settings.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/attendance_math.dart';
import '../../domain/dates.dart';
import '../../domain/habit_logic.dart';
import '../../domain/progression.dart';
import '../../domain/rank.dart';
import '../../domain/stats.dart';
import '../attendance/attendance_screen.dart' show allAttendanceProvider;
import '../habits/habit_providers.dart';

/// Every live habit's history (for consistency, streaks and heatmaps).
final habitHistoriesProvider = Provider<List<HabitHistory>?>((ref) {
  final v = ref.watch(habitViewsProvider).value;
  return v?.map((x) => x.history).toList();
});

/// Study sessions over the last year.
final yearSessionsProvider = StreamProvider<List<StudySession>>((ref) {
  final today = ref.watch(todayProvider).value;
  if (today == null) return const Stream.empty();
  return ref
      .watch(studyRepositoryProvider)
      .watchSessions(today.addDays(-365), today);
});

/// Planner tasks over the last year.
final recentTasksProvider = StreamProvider<List<PlannerTask>>((ref) {
  final today = ref.watch(todayProvider).value;
  if (today == null) return const Stream.empty();
  return ref
      .watch(plannerRepositoryProvider)
      .watchRange(today.addDays(-365), today);
});

final rankSnapshotsProvider = StreamProvider<List<RankSnapshot>>((ref) {
  final today = ref.watch(todayProvider).value;
  if (today == null) return const Stream.empty();
  return ref
      .watch(rankRepositoryProvider)
      .watchSnapshots(today.addDays(-365), today);
});

final overallStreaksProvider = Provider<OverallStreaks?>((ref) {
  final h = ref.watch(habitHistoriesProvider);
  final today = ref.watch(todayProvider).value;
  if (h == null || today == null) return null;
  return overallStreaks(h, today);
});

final attendanceSummaryProvider = Provider<AttendanceSummary?>((ref) {
  final days = ref.watch(allAttendanceProvider).value;
  if (days == null) return null;
  final target = watchSetting(ref, (s) => s.targetPercent);
  final off = watchSetting(ref, (s) => s.offDays);
  return AttendanceSummary.of(days, target: target / 100, offDays: off);
});

/// The live style score (spec 7), recomputed whenever any input changes.
/// Every number comes straight from the database records (spec 8).
final styleScoreProvider = Provider<StyleScore?>((ref) {
  final habits = ref.watch(habitHistoriesProvider);
  final today = ref.watch(todayProvider).value;
  final sessions = ref.watch(yearSessionsProvider).value;
  final att = ref.watch(attendanceSummaryProvider);
  if (habits == null || today == null || sessions == null || att == null) {
    return null;
  }
  final ws = ref.watch(weekStartProvider);
  final weekFrom = today.startOfWeek(ws);
  final weekMs = sessions
      .where((s) => !s.date.isBefore(weekFrom))
      .fold<int>(0, (a, s) => a + s.accumulatedMs);
  return computeStyleScore(
    StyleInputs(
      consistency7: consistency(habits, today, 7),
      consistency30: consistency(habits, today, 30),
      overallStreak: overallStreaks(habits, today).current,
      weeklyStudyMinutes: weekMs ~/ 60000,
      weeklyStudyTarget: watchSetting(ref, (s) => s.weeklyStudyMin),
      attendancePercent: att.percent,
      attendanceTargetPercent: watchSetting(ref, (s) => s.targetPercent),
    ),
  );
});

/// Lifetime XP, from every record ever kept (not just the last year), so a
/// level is never lost because old days scrolled out of view.
final xpProvider = StreamProvider<int>((ref) {
  final db = ref.watch(databaseProvider);
  return db
      .customSelect(
        'SELECT '
        '(SELECT COUNT(*) FROM habit_entries '
        ' WHERE completed = 1 AND deleted_at IS NULL) AS habits, '
        '(SELECT COALESCE(SUM(accumulated_ms), 0) FROM study_sessions '
        ' WHERE deleted_at IS NULL) AS focus, '
        '(SELECT COUNT(*) FROM attendance_days '
        " WHERE status = 'present' AND deleted_at IS NULL) AS present",
        readsFrom: {db.habitEntries, db.studySessions, db.attendanceDays},
      )
      .watchSingle()
      .map(
        (r) => xpFor(
          habitsDone: r.read<int>('habits'),
          focusMinutes: r.read<int>('focus') ~/ 60000,
          presentDays: r.read<int>('present'),
        ),
      );
});

final levelProvider = Provider<LevelInfo>(
  (ref) => levelFor(ref.watch(xpProvider).value ?? 0),
);

/// Focus time (ms) per local day over the last year.
final focusPerDayProvider = Provider<Map<LocalDate, int>>((ref) {
  final out = <LocalDate, int>{};
  for (final s
      in ref.watch(yearSessionsProvider).value ?? const <StudySession>[]) {
    out[s.date] = (out[s.date] ?? 0) + s.accumulatedMs;
  }
  return out;
});
