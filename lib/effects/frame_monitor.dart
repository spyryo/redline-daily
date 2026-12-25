import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// Rolling frame-time stats from the engine (build + raster per frame).
class FrameStats {
  const FrameStats(this.frames, this.avgMs, this.slowFraction);
  final int frames;
  final double avgMs;

  /// Fraction of frames slower than the 60 fps budget.
  final double slowFraction;

  double get fps => avgMs <= 0 ? 0 : (1000 / avgMs).clamp(0, 60);

  @override
  String toString() =>
      'frames=$frames avg=${avgMs.toStringAsFixed(2)}ms '
      'slow=${(slowFraction * 100).toStringAsFixed(1)}%';
}

/// Watches frame timings. After a 5 s warm-up, when more than 25% of frames
/// miss the 16.7 ms budget in two 3 s windows in a row (each with at least
/// 30 frames),
/// [onSlow] is called (the app then steps CRT intensity
/// down one level, spec 4). Only runs in profile/release builds, because
/// debug-mode timings are not representative.
class FrameMonitor {
  FrameMonitor({required this.onSlow, this.onStats, this.force = false});

  final void Function(FrameStats) onSlow;
  final void Function(FrameStats)? onStats;

  /// Run even in debug mode (for tests / diagnostics).
  final bool force;

  static const _budgetUs = 16667;
  static const _window = Duration(seconds: 3);
  static const _slowLimit = 0.25;
  static const _cooldown = Duration(seconds: 10);

  /// Startup frames (shader warm-up, first layout) are ignored.
  static const _warmUp = Duration(seconds: 5);

  /// A window with fewer frames (an idle screen) says nothing about speed.
  static const _minFrames = 30;

  /// Slow windows needed in a row before stepping down.
  static const _slowWindowsNeeded = 2;

  final _durations = <int>[];
  DateTime _windowStart = DateTime.now();
  DateTime _lastDegrade = DateTime.fromMillisecondsSinceEpoch(0);
  bool _running = false;
  late DateTime _startedAt;
  int _slowStreak = 0;

  void start() {
    if (_running || (kDebugMode && !force)) return;
    _running = true;
    _startedAt = DateTime.now();
    _windowStart = _startedAt;
    _slowStreak = 0;
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  void stop() {
    if (!_running) return;
    _running = false;
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
  }

  void _onTimings(List<ui.FrameTiming> timings) {
    for (final t in timings) {
      // Build and raster run on separate threads; the slower one bounds fps.
      final b = t.buildDuration.inMicroseconds;
      final r = t.rasterDuration.inMicroseconds;
      _durations.add(b > r ? b : r);
    }
    final now = DateTime.now();
    if (now.difference(_windowStart) < _window) return;
    final warm = now.difference(_startedAt) >= _warmUp;
    if (warm && _durations.length >= _minFrames) {
      final stats = evaluate(_durations);
      onStats?.call(stats);
      _slowStreak = isSlow(stats) ? _slowStreak + 1 : 0;
      if (_slowStreak >= _slowWindowsNeeded &&
          now.difference(_lastDegrade) > _cooldown) {
        _lastDegrade = now;
        _slowStreak = 0;
        onSlow(stats);
      }
    }
    _durations.clear();
    _windowStart = now;
  }

  /// Pure function, unit-tested.
  static FrameStats evaluate(List<int> frameUs) {
    if (frameUs.isEmpty) return const FrameStats(0, 0, 0);
    final total = frameUs.fold<int>(0, (a, b) => a + b);
    final slow = frameUs.where((d) => d > _budgetUs).length;
    return FrameStats(
      frameUs.length,
      total / frameUs.length / 1000,
      slow / frameUs.length,
    );
  }

  static bool isSlow(FrameStats s) => s.slowFraction > _slowLimit;
}
