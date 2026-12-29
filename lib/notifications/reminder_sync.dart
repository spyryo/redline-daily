import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/settings.dart';
import '../data/providers.dart';
import '../domain/habit_logic.dart';
import '../domain/reminder_plan.dart';
import '../features/habits/habit_providers.dart';
import '../features/planner/planner_providers.dart';
import '../l10n/strings.dart';
import 'notification_service.dart';

/// Keeps the scheduled habit/task/summary reminders in step with the data
/// and the notification settings. Watch it once from the app root.
final reminderSyncProvider = Provider<void>((ref) {
  final views = ref.watch(habitViewsProvider).value;
  final today = ref.watch(todayProvider).value;
  if (views == null || today == null) return;
  final tasks = ref
      .watch(tasksInRangeProvider((today, today.addDays(6))))
      .value;
  if (tasks == null) return;
  final habitsOn = watchSetting(ref, (s) => s.notifyHabits);
  final tasksOn = watchSetting(ref, (s) => s.notifyTasks);
  final summary = watchSetting(ref, (s) => s.summaryMinute);
  final nudge = watchSetting(ref, (s) => s.nudgeMinute);
  final recaps = watchSetting(ref, (s) => s.notifyRecaps);

  final plan = planReminders(
    now: DateTime.now(),
    habits: [
      for (final v in views)
        HabitReminderSource(
          id: v.habit.id,
          name: v.habit.name,
          minutes: v.habit.reminderMinutes,
          isDue: v.history.isDueToday,
          isDone: (d) => v.entries[d]?.completed ?? false,
          streak: v.streak.current,
        ),
    ],
    tasks: [
      for (final t in tasks)
        if (t.date != null)
          TaskReminderSource(
            id: t.id,
            title: t.title,
            date: t.date!,
            minutes: t.reminderMinutes,
            done: !t.open,
          ),
    ],
    text: const ReminderText(
      habitTitle: S.reminderHabit,
      taskTitle: S.reminderTask,
      summaryTitle: S.reminderSummary,
      summaryBody: S.reminderSummaryBody,
      nudgeTitle: S.reminderNudge,
      nudgeBody: S.reminderNudgeBody,
      recapWeekTitle: S.recapWeekReady,
      recapMonthTitle: S.recapMonthReady,
      recapBody: S.recapBody,
    ),
    habitsOn: habitsOn,
    tasksOn: tasksOn,
    summaryMinute: summary,
    nudgeMinute: nudge,
    recapsOn: recaps,
  );
  // Coalesce bursts of changes into one reschedule.
  scheduleMicrotask(
    () => ref.read(notificationServiceProvider).setReminders(plan),
  );
});

/// Applies a DONE tap from a notification: completes today's habit entry
/// at its goal, or checks the task off.
Future<void> applyReminderDone(WidgetRef ref, ReminderDone d) async {
  switch (d.kind) {
    case ReminderKind.habit:
      final repo = ref.read(habitRepositoryProvider);
      final h = await repo.getHabit(d.targetId);
      if (h == null) return;
      final today = ref.read(clockProvider).today();
      await repo.setEntry(
        d.targetId,
        today,
        value: goalValue(h.goalType, h.goalTarget),
        completed: true,
      );
    case ReminderKind.task:
      await ref.read(plannerRepositoryProvider).setDone(d.targetId, true);
    case ReminderKind.summary || ReminderKind.nudge || ReminderKind.recap:
      break;
  }
}

/// Keeps reminders scheduled and listens for DONE taps. Sits once under
/// the app's ProviderScope.
class ReminderHost extends ConsumerStatefulWidget {
  const ReminderHost({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<ReminderHost> createState() => _ReminderHostState();
}

class _ReminderHostState extends ConsumerState<ReminderHost> {
  StreamSubscription<ReminderDone>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = ref
        .read(notificationServiceProvider)
        .doneTaps
        .listen((d) => applyReminderDone(ref, d));
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(reminderSyncProvider);
    return widget.child;
  }
}
