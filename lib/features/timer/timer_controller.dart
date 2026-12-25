import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/settings.dart';
import '../../audio/sound_service.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/dates.dart';
import '../../domain/timer_engine.dart';
import '../../l10n/strings.dart';
import '../../notifications/notification_service.dart';

/// Where the running timer is kept between launches (device-local).
const kTimerStateKey = 'local.timer.state';

/// Saved state loaded at startup (main.dart overrides it).
final initialTimerStateProvider = Provider<TimerState>(
  (ref) => const TimerState(),
);

enum TimerEventKind { focusDone, breakDone, sessionSaved }

/// Something the UI celebrates or announces.
class TimerEvent {
  const TimerEvent(this.kind, {this.ms = 0, this.label = ''});
  final TimerEventKind kind;

  /// Focused time of the finished session, and its label.
  final int ms;
  final String label;
}

/// Sessions shorter than this are taken as a mis-tap and not saved.
const kMinSessionMs = 10 * 1000;

/// Label for time that somehow has none, so it is never thrown away.
const kFallbackLabel = 'FOCUS';

/// Accents given to new labels in turn, so they stay tellable apart.
const _labelAccents = ['live', 'info', 'primaryHot', 'title', 'primary'];

PomodoroConfig pomodoroOf(AppSettings s) => PomodoroConfig(
  focusMin: s.focusMin,
  shortMin: s.shortMin,
  longMin: s.longMin,
  cyclesBeforeLong: s.cyclesBeforeLong,
  autoAdvance: s.autoAdvance,
);

String phaseLabel(TimerState s, PomodoroConfig c) => switch (s.mode) {
  TimerMode.stopwatch => S.stopwatch,
  TimerMode.pomodoro => switch (s.phase) {
    Phase.focus => '${S.focus} ${s.cycle}/${c.cyclesBeforeLong}',
    Phase.shortBreak => S.shortBreak,
    Phase.longBreak => S.longBreak,
  },
};

class TimerController extends Notifier<TimerState> {
  Timer? _tick;
  final _events = StreamController<TimerEvent>.broadcast();
  Stream<TimerEvent> get events => _events.stream;

  Clock get _clock => ref.read(clockProvider);
  int get _now => _clock.nowUtcMs();
  PomodoroConfig get config => pomodoroOf(ref.read(appSettingsProvider));

  @override
  TimerState build() {
    ref.onDispose(() {
      _tick?.cancel();
      _events.close();
    });
    final s = ref.read(initialTimerStateProvider);
    // Finished while the app was closed: complete it on the next tick.
    if (s.running) scheduleMicrotask(() => _ensureTicking());
    return s;
  }

  void _set(TimerState s) {
    state = s;
    ref
        .read(settingsRepositoryProvider)
        .set(kTimerStateKey, s.encode())
        .ignore();
    _ensureTicking();
    _syncNotifications();
  }

  void _ensureTicking() {
    if (state.running && _tick == null) {
      _tick = Timer.periodic(
        const Duration(milliseconds: 500),
        (_) => _onTick(),
      );
      _onTick();
    } else if (!state.running) {
      _tick?.cancel();
      _tick = null;
    }
  }

  /// Runs the phase-end check now (the periodic tick calls this).
  void checkNow() => _onTick();

  void _onTick() {
    if (state.phaseOver(_now, config)) _finishPhase(completed: true);
  }

  void _syncNotifications() {
    final n = ref.read(notificationServiceProvider);
    final s = state;
    final c = config;
    if (!s.running) {
      n.cancelOngoing();
      n.cancelPhaseEnd();
      return;
    }
    final label = phaseLabel(s, c);
    if (s.mode == TimerMode.pomodoro) {
      final endsAt = _now + s.remainingMs(_now, c);
      n.showOngoing(label, endsAtUtcMs: endsAt);
      n.schedulePhaseEnd(
        endsAt,
        s.phase == Phase.focus ? S.focusComplete : S.breakOver,
        s.phase == Phase.focus ? S.focusCompleteBody : S.breakOverBody,
      );
    } else {
      n.showOngoing(label, startedAtUtcMs: _now - s.elapsedMs(_now));
    }
  }

  // ------------------------------------------------------------ actions ---

  /// Starts or resumes. A new focus session needs a label first (see
  /// [startWithLabel]), so this does nothing without one.
  void start() {
    if (state.running || (needsLabel && state.subjectId == null)) return;
    ref.read(soundServiceProvider).play(Sfx.sessionStart);
    _set(state.start(_now));
  }

  /// True when START begins a new focus session rather than resuming one or
  /// starting a break.
  bool get needsLabel =>
      state.isIdle &&
      (state.mode == TimerMode.stopwatch || state.phase == Phase.focus);

  bool _starting = false;

  /// Labels the session and starts it. Reuses an existing label whatever
  /// its letter case; blank labels are refused.
  Future<bool> startWithLabel(String label) async {
    final name = label.trim();
    if (name.isEmpty || state.running || _starting) return false;
    _starting = true;
    try {
      state = state.withSubject(await ensureLabel(name));
      start();
      return true;
    } finally {
      _starting = false;
    }
  }

  Future<String> ensureLabel(String label) async {
    final name = label.trim().toUpperCase();
    final repo = ref.read(studyRepositoryProvider);
    final all = await repo.watchSubjects().first;
    for (final s in all) {
      if (s.name.toUpperCase() == name) return s.id!;
    }
    return repo.saveSubject(
      Subject(
        name: name,
        accent: _labelAccents[all.length % _labelAccents.length],
      ),
    );
  }

  void pause() => _set(state.pause(_now));

  void toggle() => state.running ? pause() : start();

  /// Discards the current phase or stopwatch run.
  void reset() => _set(state.reset());

  void selectSubject(String? id) => _set(state.withSubject(id));

  void setMode(TimerMode m) {
    if (m == state.mode) return;
    _set(state.switchMode(m));
  }

  void lap() {
    if (state.mode == TimerMode.stopwatch && state.running) {
      ref.read(soundServiceProvider).play(Sfx.uiClick);
      _set(state.lap(_now));
    }
  }

  /// Ends the Pomodoro phase early. Focus time so far is
  /// still saved as a (shorter) session.
  Future<void> skip() => _finishPhase(completed: false);

  /// Stopwatch: stops and saves the session.
  Future<bool> stopAndSave() async {
    final s = state.pause(_now);
    final ms = s.elapsedMs(_now);
    // Reset first: a second tap must not save the same run twice.
    _set(s.reset());
    final label = await _saveSession(s, ms);
    if (label != null) {
      _events.add(
        TimerEvent(TimerEventKind.sessionSaved, ms: ms, label: label),
      );
    }
    return label != null;
  }

  Future<void> _finishPhase({required bool completed}) async {
    final s = state;
    final c = config;
    if (s.mode != TimerMode.pomodoro) return;
    final now = _now;
    final wasFocus = s.phase == Phase.focus;
    // A completed phase counts exactly its length, even if the app noticed
    // late (it was closed or asleep when it ended).
    final focusMs = completed ? s.phaseMs(c) : s.elapsedMs(now);
    _set(s.advance(c, now, autoStart: c.autoAdvance));
    final sound = ref.read(soundServiceProvider);
    if (wasFocus) {
      final label = await _saveSession(s, focusMs);
      if (completed) {
        sound.play(Sfx.timerEnd);
        if (ref.read(appSettingsProvider).notifyTimer) {
          ref
              .read(notificationServiceProvider)
              .alert(S.focusComplete, S.focusCompleteBody);
        }
        _events.add(
          TimerEvent(
            TimerEventKind.focusDone,
            ms: focusMs,
            label: label ?? kFallbackLabel,
          ),
        );
      } else if (label != null) {
        _events.add(
          TimerEvent(TimerEventKind.sessionSaved, ms: focusMs, label: label),
        );
      }
    } else {
      sound.play(Sfx.phaseChange);
      if (completed) {
        if (ref.read(appSettingsProvider).notifyTimer) {
          ref
              .read(notificationServiceProvider)
              .alert(S.breakOver, S.breakOverBody);
        }
        _events.add(const TimerEvent(TimerEventKind.breakDone));
      }
    }
  }

  /// Saves the session and returns its label, or null when too short.
  Future<String?> _saveSession(TimerState s, int ms) async {
    final startMs = s.sessionStartMs;
    if (startMs == null || ms < kMinSessionMs) return null;
    final repo = ref.read(studyRepositoryProvider);
    final known = await repo.watchSubjects().first;
    final match = known.where((x) => x.id == s.subjectId).firstOrNull;
    final subject = match?.id ?? await ensureLabel(kFallbackLabel);
    await repo.saveSession(
      StudySession(
        subjectId: subject,
        mode: s.mode == TimerMode.pomodoro
            ? StudyMode.pomodoro
            : StudyMode.stopwatch,
        startUtc: startMs,
        endUtc: startMs + ms,
        accumulatedMs: ms,
        // Bucketed by the local day the session started on (spec 9).
        date: LocalDate.fromUtcMs(startMs),
      ),
    );
    return match?.name ?? kFallbackLabel;
  }
}

final timerControllerProvider = NotifierProvider<TimerController, TimerState>(
  TimerController.new,
);
