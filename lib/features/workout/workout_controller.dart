import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/metrics.dart';
import '../../domain/workout.dart';

const _kKey = 'local.workout';

/// The guided workout under way, if any. Stored on every change, so closing
/// the app in the middle of a ride does not lose it.
class WorkoutController extends Notifier<WorkoutRun?> {
  @override
  WorkoutRun? build() {
    _load();
    return null;
  }

  int get _now => ref.read(clockProvider).nowUtcMs();

  Future<void> _load() async {
    final raw = await ref.read(settingsRepositoryProvider).get(_kKey);
    if (!ref.mounted || state != null) return;
    final run = WorkoutRun.tryDecode(raw);
    final since = run?.runningSince;
    // Left running long past its end: nobody is still on that bike.
    if (run == null ||
        (since != null &&
            _now - since >
                run.totalMs + const Duration(hours: 3).inMilliseconds)) {
      return;
    }
    state = run;
  }

  void _set(WorkoutRun? r) {
    state = r;
    ref.read(settingsRepositoryProvider).set(_kKey, r?.encode() ?? '').ignore();
  }

  /// Starts [task], or carries on when it is the one under way.
  void begin(PlannerTask task) {
    if (state?.taskId == task.id) return;
    _set(
      WorkoutRun(
        taskId: task.id!,
        title: task.title,
        steps: parseWorkout(task.note),
      ).resume(_now),
    );
  }

  void toggle() {
    final s = state;
    if (s != null) _set(s.running ? s.pause(_now) : s.resume(_now));
  }

  void skip() => state == null ? null : _set(state!.skip(_now));
  void back() => state == null ? null : _set(state!.back(_now));
  void pause() => state == null ? null : _set(state!.pause(_now));
  void discard() => _set(null);

  /// Ticks the task off and logs the minutes ridden and, if given, how hard
  /// it was.
  Future<void> finish({int? effort}) async {
    final s = state;
    if (s == null) return;
    final minutes = (s.riddenMs(_now) / 60000).round();
    _set(null);
    await ref.read(plannerRepositoryProvider).setDone(s.taskId, true);
    final repo = ref.read(measurementRepositoryProvider);
    final today = ref.read(clockProvider).today();
    if (minutes > 0) {
      // A second workout on the same day adds to the first.
      final before = (await repo.watchRange(today, today).first)
          .where((m) => m.metric == Metric.rideMinutes.name)
          .fold<double>(0, (a, m) => a + m.value);
      await repo.put(
        Metric.rideMinutes.name,
        today,
        (before + minutes).clamp(0, Metric.rideMinutes.max),
      );
    }
    if (effort != null) {
      await repo.put(Metric.effort.name, today, effort.toDouble());
    }
  }
}

final workoutProvider = NotifierProvider<WorkoutController, WorkoutRun?>(
  WorkoutController.new,
);
