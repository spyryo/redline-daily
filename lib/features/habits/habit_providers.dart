import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/settings.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/dates.dart';
import '../../domain/habit_logic.dart';
import '../../domain/repeat_rule.dart';

/// Today's local date. Re-emits when the day rolls over at midnight.
final todayProvider = StreamProvider<LocalDate>((ref) {
  final clock = ref.watch(clockProvider);
  final controller = StreamController<LocalDate>();
  var last = clock.today();
  controller.add(last);
  final timer = Timer.periodic(const Duration(seconds: 20), (_) {
    final now = clock.today();
    if (now != last) {
      last = now;
      controller.add(now);
    }
  });
  ref.onDispose(() {
    timer.cancel();
    controller.close();
  });
  return controller.stream;
});

/// Week start from settings (1 = Monday).
final weekStartProvider = Provider<int>(
  (ref) => watchSetting(ref, (s) => s.weekStart),
);

final activeHabitsProvider = StreamProvider<List<Habit>>(
  (ref) => ref.watch(habitRepositoryProvider).watchHabits(),
);

final archivedHabitsProvider = StreamProvider<List<Habit>>(
  (ref) => ref.watch(habitRepositoryProvider).watchHabits(archived: true),
);

/// How far back history is loaded for streaks, rates and the heatmap.
const kHistoryDays = 400;

final _recentEntriesProvider = StreamProvider<List<HabitEntry>>((ref) {
  final today = ref.watch(todayProvider).value;
  if (today == null) return const Stream.empty();
  return ref
      .watch(habitRepositoryProvider)
      .watchEntries(today.addDays(-kHistoryDays), today);
});

/// One habit with everything the UI shows about it today.
class HabitView {
  HabitView({
    required this.habit,
    required this.rule,
    required this.history,
    required this.entries,
    required this.today,
  });

  final Habit habit;
  final RepeatRule rule;
  final HabitHistory history;

  /// Entries by date (live only).
  final Map<LocalDate, HabitEntry> entries;
  final LocalDate today;

  String get id => habit.id!;
  HabitEntry? entryOn(LocalDate d) => entries[d];
  int valueOn(LocalDate d) => entryOn(d)?.value ?? 0;
  bool doneOn(LocalDate d) => entryOn(d)?.completed ?? false;
  bool dueOn(LocalDate d) => history.isDueToday(d);
  double progressOn(LocalDate d) =>
      goalProgress(habit.goalType, habit.goalTarget, valueOn(d));

  HabitEntry? get todayEntry => entries[today];
  int get todayValue => todayEntry?.value ?? 0;
  bool get doneToday => todayEntry?.completed ?? false;
  bool get dueToday => history.isDueToday(today);
  StreakInfo get streak => history.streak(today);
  double get progress =>
      goalProgress(habit.goalType, habit.goalTarget, todayValue);
}

List<HabitView> _views(
  List<Habit> habits,
  List<HabitEntry> entries,
  LocalDate today,
  int weekStart,
) {
  final byHabit = <String, Map<LocalDate, HabitEntry>>{};
  for (final e in entries) {
    (byHabit[e.habitId] ??= {})[e.date] = e;
  }
  return [
    for (final h in habits)
      () {
        final rule = RepeatRule.decode(h.repeat);
        final es = byHabit[h.id] ?? const {};
        return HabitView(
          habit: h,
          rule: rule,
          entries: es,
          today: today,
          history: HabitHistory(
            rule: rule,
            start: h.startDate,
            end: h.endDate,
            weekStart: weekStart,
            completed: [
              for (final e in es.values)
                if (e.completed) e.date,
            ],
          ),
        );
      }(),
  ];
}

final habitViewsProvider = Provider<AsyncValue<List<HabitView>>>((ref) {
  final habits = ref.watch(activeHabitsProvider);
  final entries = ref.watch(_recentEntriesProvider);
  final today = ref.watch(todayProvider);
  final ws = ref.watch(weekStartProvider);
  if (habits.hasError) return AsyncError(habits.error!, habits.stackTrace!);
  if (entries.hasError) return AsyncError(entries.error!, entries.stackTrace!);
  final h = habits.value, e = entries.value, t = today.value;
  if (h == null || e == null || t == null) return const AsyncLoading();
  return AsyncData(_views(h, e, t, ws));
});

/// A habit's view by id (also archived ones, for the detail screen).
final habitViewProvider = Provider.family<HabitView?, String>((ref, id) {
  final active = ref.watch(habitViewsProvider).value ?? const [];
  for (final v in active) {
    if (v.id == id) return v;
  }
  final archived = ref.watch(archivedHabitsProvider).value ?? const [];
  final entries = ref.watch(_recentEntriesProvider).value ?? const [];
  final today = ref.watch(todayProvider).value;
  if (today == null) return null;
  final match = archived.where((h) => h.id == id).toList();
  if (match.isEmpty) return null;
  return _views(match, entries, today, ref.watch(weekStartProvider)).single;
});

/// Running timers for timed habits: habit id -> start instant (UTC ms).
/// Timestamp-based, so it stays correct while the app is in the background.
/// Kept in memory; the full persistent timer arrives with Stage 6.
class HabitTimers extends Notifier<Map<String, int>> {
  @override
  Map<String, int> build() => const {};

  void start(String id, int nowUtcMs) => state = {...state, id: nowUtcMs};

  /// Stops and returns the elapsed seconds.
  int stop(String id, int nowUtcMs) {
    final s = state[id];
    state = {...state}..remove(id);
    return s == null ? 0 : ((nowUtcMs - s) / 1000).floor();
  }
}

final habitTimersProvider = NotifierProvider<HabitTimers, Map<String, int>>(
  HabitTimers.new,
);
