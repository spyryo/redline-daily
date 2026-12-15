/// Study timer maths (spec 6.4). Timestamp-based: a running segment stores
/// when it started and earlier segments are summed into [accumulatedMs], so
/// elapsed time is always `accumulated + (now - startedAt)`. Nothing counts
/// ticks, so sleep, minimising or a restart cannot make it drift.
library;

import 'dart:convert';

enum TimerMode { pomodoro, stopwatch }

enum Phase { focus, shortBreak, longBreak }

class PomodoroConfig {
  const PomodoroConfig({
    this.focusMin = 25,
    this.shortMin = 5,
    this.longMin = 15,
    this.cyclesBeforeLong = 4,
    this.autoAdvance = false,
  });

  final int focusMin, shortMin, longMin, cyclesBeforeLong;
  final bool autoAdvance;

  int minutesFor(Phase p) => switch (p) {
    Phase.focus => focusMin,
    Phase.shortBreak => shortMin,
    Phase.longBreak => longMin,
  };
}

/// Immutable timer state. Every method returns a new state.
class TimerState {
  const TimerState({
    this.mode = TimerMode.pomodoro,
    this.phase = Phase.focus,
    this.cycle = 1,
    this.running = false,
    this.startedAtMs,
    this.accumulatedMs = 0,
    this.sessionStartMs,
    this.laps = const [],
    this.subjectId,
  });

  final TimerMode mode;
  final Phase phase;

  /// Focus round number, 1-based (FOCUS 2/4).
  final int cycle;
  final bool running;

  /// UTC ms when the current running segment began.
  final int? startedAtMs;
  final int accumulatedMs;

  /// UTC ms when the current session (focus phase or stopwatch run) first
  /// started; becomes the saved session's start.
  final int? sessionStartMs;

  /// Stopwatch lap marks (elapsed ms at each lap).
  final List<int> laps;
  final String? subjectId;

  bool get isIdle => !running && accumulatedMs == 0;

  int elapsedMs(int nowMs) =>
      accumulatedMs +
      (running && startedAtMs != null ? nowMs - startedAtMs! : 0);

  int phaseMs(PomodoroConfig c) => c.minutesFor(phase) * 60000;

  /// Pomodoro: time left in the phase (never negative). Stopwatch: 0.
  int remainingMs(int nowMs, PomodoroConfig c) => mode == TimerMode.stopwatch
      ? 0
      : (phaseMs(c) - elapsedMs(nowMs)).clamp(0, 1 << 62);

  bool phaseOver(int nowMs, PomodoroConfig c) =>
      mode == TimerMode.pomodoro && running && elapsedMs(nowMs) >= phaseMs(c);

  /// 0..1 progress through the phase (stopwatch: within the current hour).
  double progress(int nowMs, PomodoroConfig c) {
    final e = elapsedMs(nowMs);
    if (mode == TimerMode.stopwatch) return (e % 3600000) / 3600000;
    final total = phaseMs(c);
    return total == 0 ? 1 : (e / total).clamp(0.0, 1.0);
  }

  TimerState _copy({
    TimerMode? mode,
    Phase? phase,
    int? cycle,
    bool? running,
    int? startedAtMs,
    bool clearStarted = false,
    int? accumulatedMs,
    int? sessionStartMs,
    bool clearSession = false,
    List<int>? laps,
    String? subjectId,
  }) => TimerState(
    mode: mode ?? this.mode,
    phase: phase ?? this.phase,
    cycle: cycle ?? this.cycle,
    running: running ?? this.running,
    startedAtMs: clearStarted ? null : (startedAtMs ?? this.startedAtMs),
    accumulatedMs: accumulatedMs ?? this.accumulatedMs,
    sessionStartMs: clearSession
        ? null
        : (sessionStartMs ?? this.sessionStartMs),
    laps: laps ?? this.laps,
    subjectId: subjectId ?? this.subjectId,
  );

  TimerState start(int nowMs) => running
      ? this
      : _copy(
          running: true,
          startedAtMs: nowMs,
          sessionStartMs: sessionStartMs ?? nowMs,
        );

  TimerState pause(int nowMs) => !running
      ? this
      : _copy(
          running: false,
          accumulatedMs: elapsedMs(nowMs),
          clearStarted: true,
        );

  /// Back to the start of the current phase (or a zeroed stopwatch).
  TimerState reset() => _copy(
    running: false,
    accumulatedMs: 0,
    clearStarted: true,
    clearSession: true,
    laps: const [],
  );

  TimerState lap(int nowMs) => _copy(laps: [...laps, elapsedMs(nowMs)]);

  TimerState withSubject(String? id) => TimerState(
    mode: mode,
    phase: phase,
    cycle: cycle,
    running: running,
    startedAtMs: startedAtMs,
    accumulatedMs: accumulatedMs,
    sessionStartMs: sessionStartMs,
    laps: laps,
    subjectId: id,
  );

  /// Switches mode; only allowed from idle (the UI asks first otherwise).
  TimerState switchMode(TimerMode m) =>
      TimerState(mode: m, subjectId: subjectId);

  /// The phase after this one: focus -> short break, or long break every
  /// [PomodoroConfig.cyclesBeforeLong] rounds; a break -> next focus round.
  (Phase, int) nextPhase(PomodoroConfig c) {
    if (phase == Phase.focus) {
      return cycle % c.cyclesBeforeLong == 0
          ? (Phase.longBreak, cycle)
          : (Phase.shortBreak, cycle);
    }
    final next = phase == Phase.longBreak ? 1 : cycle + 1;
    return (Phase.focus, next);
  }

  /// Ends the phase (finished or skipped) and moves to the next one, which
  /// starts at [nowMs] when [autoStart] is true.
  TimerState advance(PomodoroConfig c, int nowMs, {required bool autoStart}) {
    final (p, cy) = nextPhase(c);
    return TimerState(
      mode: mode,
      phase: p,
      cycle: cy,
      running: autoStart,
      startedAtMs: autoStart ? nowMs : null,
      sessionStartMs: autoStart ? nowMs : null,
      subjectId: subjectId,
    );
  }

  Map<String, Object?> toJson() => {
    'mode': mode.name,
    'phase': phase.name,
    'cycle': cycle,
    'running': running,
    'startedAtMs': startedAtMs,
    'accumulatedMs': accumulatedMs,
    'sessionStartMs': sessionStartMs,
    'laps': laps,
    'subjectId': subjectId,
  };

  String encode() => jsonEncode(toJson());

  static TimerState decode(String? s) {
    if (s == null) return const TimerState();
    try {
      final m = jsonDecode(s) as Map<String, Object?>;
      T pick<T extends Enum>(List<T> v, Object? n, T d) =>
          v.where((x) => x.name == n).firstOrNull ?? d;
      return TimerState(
        mode: pick(TimerMode.values, m['mode'], TimerMode.pomodoro),
        phase: pick(Phase.values, m['phase'], Phase.focus),
        cycle: (m['cycle'] as int?) ?? 1,
        running: (m['running'] as bool?) ?? false,
        startedAtMs: m['startedAtMs'] as int?,
        accumulatedMs: (m['accumulatedMs'] as int?) ?? 0,
        sessionStartMs: m['sessionStartMs'] as int?,
        laps: [
          for (final x in (m['laps'] as List? ?? const []))
            if (x is int) x,
        ],
        subjectId: m['subjectId'] as String?,
      );
    } catch (_) {
      return const TimerState();
    }
  }
}

/// `MM:SS`, or `H:MM:SS` from one hour.
String clockText(int ms) {
  final s = (ms / 1000).ceil();
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
}

/// Stopwatch display rounds down (a running clock never shows the future).
String stopwatchText(int ms) {
  final s = ms ~/ 1000;
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
}

/// Countdown status (spec 6.4): calm, warning under 7 days, critical under
/// 48 hours (red only when critical), done once passed.
enum CountdownStatus { calm, warning, critical, done }

CountdownStatus countdownStatus(int targetMs, int nowMs) {
  final left = targetMs - nowMs;
  if (left <= 0) return CountdownStatus.done;
  if (left < 48 * 3600000) return CountdownStatus.critical;
  if (left < 7 * 24 * 3600000) return CountdownStatus.warning;
  return CountdownStatus.calm;
}

/// (days, hours, minutes, seconds) left, all zero once passed.
(int, int, int, int) dhms(int targetMs, int nowMs) {
  final s = ((targetMs - nowMs) / 1000).floor().clamp(0, 1 << 40);
  return (s ~/ 86400, (s % 86400) ~/ 3600, (s % 3600) ~/ 60, s % 60);
}
