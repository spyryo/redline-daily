import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/settings.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/attendance_math.dart';
import '../../domain/habit_logic.dart';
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

/// Planner tasks over the last 90 days.
final recentTasksProvider = StreamProvider<List<PlannerTask>>((ref) {
  final today = ref.watch(todayProvider).value;
  if (today == null) return const Stream.empty();
  return ref
      .watch(plannerRepositoryProvider)
      .watchRange(today.addDays(-90), today);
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
