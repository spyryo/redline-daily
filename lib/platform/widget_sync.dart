import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/settings.dart';
import '../data/models.dart';
import '../data/providers.dart';
import '../data/repositories.dart';
import '../domain/habit_logic.dart';
import '../domain/progression.dart';
import '../domain/timer_engine.dart';
import '../domain/widget_snapshot.dart';
import '../features/habits/habit_providers.dart';
import '../features/planner/planner_providers.dart' show subjectsProvider;
import '../features/stats/stats_providers.dart';
import '../features/timer/label_sheet.dart';
import '../features/timer/timer_controller.dart';
import 'native_bridge.dart';

/// What the home-screen widgets should show now; null while loading.
final widgetSnapshotProvider = Provider<WidgetSnapshot?>((ref) {
  final today = ref.watch(todayProvider).value;
  final views = ref.watch(habitViewsProvider).value;
  final score = ref.watch(styleScoreProvider);
  if (today == null || views == null || score == null) return null;
  final timer = ref.watch(timerControllerProvider);
  final cfg = watchSetting(ref, pomodoroOf);
  final now = ref.read(clockProvider).nowUtcMs();
  final pomodoro = timer.mode == TimerMode.pomodoro;
  return WidgetSnapshot(
    rank: score.rank.label,
    score: score.display,
    toNext: score.toNext,
    level: ref.watch(levelProvider).level,
    streak: ref.watch(overallStreaksProvider)?.current ?? 0,
    remark: rankRemark(score.rank, today),
    focusToday: today,
    focusMinutes: (ref.watch(focusPerDayProvider)[today] ?? 0) ~/ 60000,
    timerLabel: timer.running
        ? (ref.watch(subjectsProvider).value ?? const <Subject>[])
                  .where((s) => s.id == timer.subjectId)
                  .firstOrNull
                  ?.name ??
              phaseLabel(timer, cfg)
        : null,
    timerEndsAtMs: timer.running && pomodoro
        ? now + timer.remainingMs(now, cfg)
        : null,
    timerStartedAtMs: timer.running && !pomodoro
        ? now - timer.elapsedMs(now)
        : null,
    days: {
      for (var i = 0; i < 7; i++)
        today.addDays(i): [
          for (final v in views)
            if (v.dueOn(today.addDays(i)))
              WidgetHabit(
                id: v.id,
                name: v.habit.name,
                done: v.doneOn(today.addDays(i)),
                canUntick: v.habit.goalType == GoalType.check,
              ),
        ],
    },
  );
});

/// Stores a tick made on a widget, exactly as if it was made in the app.
Future<void> applyWidgetTick(HabitRepository repo, WidgetTick t) async {
  final h = await repo.getHabit(t.habitId);
  if (h == null) return;
  if (t.done) {
    await repo.setEntry(
      t.habitId,
      t.date,
      value: goalValue(h.goalType, h.goalTarget),
      completed: true,
    );
  } else if (h.goalType == GoalType.check) {
    await repo.clearEntry(t.habitId, t.date);
  }
}

/// Keeps the Android widgets in step with the app. Sits in the shell, does
/// nothing on other platforms.
class WidgetSyncHost extends ConsumerStatefulWidget {
  const WidgetSyncHost({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<WidgetSyncHost> createState() => _WidgetSyncHostState();
}

class _WidgetSyncHostState extends ConsumerState<WidgetSyncHost>
    with WidgetsBindingObserver {
  Timer? _push;
  String? _sent;
  Future<void> _pulling = Future.value();

  @override
  void initState() {
    super.initState();
    if (!NativeBridge.isAndroid) return;
    WidgetsBinding.instance.addObserver(this);
    NativeBridge.onWidget(_pull);
    WidgetsBinding.instance.addPostFrameCallback((_) => _pull());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _push?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _pull();
    // Leaving the app: the home screen is what the user sees next.
    if (state == AppLifecycleState.paused) _send();
  }

  /// One pull at a time, so no tick is applied twice.
  void _pull() => _pulling = _pulling.then((_) => _doPull()).catchError((e) {
    debugPrint('[widgets] $e');
  });

  Future<void> _doPull() async {
    if (!mounted) return;
    final raw = jsonDecode(await NativeBridge.peekWidgetTicks() ?? '[]');
    if (raw is List && raw.isNotEmpty) {
      final repo = ref.read(habitRepositoryProvider);
      for (final r in raw) {
        final t = WidgetTick.tryParse(r);
        if (t != null) await applyWidgetTick(repo, t);
      }
      await NativeBridge.clearWidgetTicks(raw.length);
    }
    final action = await NativeBridge.takeLaunchAction();
    if (action == null || !mounted) return;
    context.go('/timer');
    if (action != 'focus') return;
    final ctl = ref.read(timerControllerProvider);
    if (!ctl.running) {
      // Let the timer screen and its labels arrive first.
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (mounted) unawaited(startFocusFlow(context, ref));
    }
  }

  void _send() {
    _push?.cancel();
    _push = null;
    final s = ref.read(widgetSnapshotProvider);
    if (s == null) return;
    final json = jsonEncode(s.toJson());
    if (json == _sent) return;
    _sent = json;
    NativeBridge.pushWidgets(json).catchError((Object e) {
      _sent = null;
      debugPrint('[widgets] $e');
    });
  }

  @override
  Widget build(BuildContext context) {
    if (NativeBridge.isAndroid) {
      ref.listen(widgetSnapshotProvider, (_, s) {
        if (s == null) return;
        // Coalesce bursts of changes.
        _push ??= Timer(const Duration(milliseconds: 400), _send);
      });
    }
    return widget.child;
  }
}
