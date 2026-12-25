import 'package:flutter_test/flutter_test.dart';
import 'package:redline_daily/domain/timer_engine.dart';

const c = PomodoroConfig(); // 25/5/15/4
const min = 60000;

void main() {
  test('elapsed accumulates across pause and resume', () {
    var s = const TimerState().start(0);
    expect(s.elapsedMs(10 * min), 10 * min);
    s = s.pause(10 * min);
    expect(s.elapsedMs(99 * min), 10 * min); // paused: frozen
    s = s.start(20 * min);
    expect(s.elapsedMs(25 * min), 15 * min);
    expect(s.sessionStartMs, 0); // first start kept
  });

  test('time passing while backgrounded counts (no tick counting)', () {
    final s = const TimerState().start(1000);
    // App asleep for 40 minutes: a single read is still exact.
    expect(s.elapsedMs(1000 + 40 * min), 40 * min);
    expect(s.remainingMs(1000 + 40 * min, c), 0);
    expect(s.phaseOver(1000 + 25 * min, c), isTrue);
    expect(s.phaseOver(1000 + 25 * min - 1, c), isFalse);
  });

  test('phase sequence: 4 focus rounds then a long break', () {
    var s = const TimerState();
    final seen = <String>[];
    for (var i = 0; i < 9; i++) {
      seen.add('${s.phase.name}${s.cycle}');
      s = s.advance(c, 0, autoStart: false);
    }
    expect(seen, [
      'focus1',
      'shortBreak1',
      'focus2',
      'shortBreak2',
      'focus3',
      'shortBreak3',
      'focus4',
      'longBreak4',
      'focus1',
    ]);
  });

  test('advance: auto-start runs the next phase from now', () {
    final s = const TimerState().start(0).advance(c, 25 * min, autoStart: true);
    expect(s.phase, Phase.shortBreak);
    expect(s.running, isTrue);
    expect(s.elapsedMs(26 * min), min);
    final m = const TimerState()
        .start(0)
        .advance(c, 25 * min, autoStart: false);
    expect(m.running, isFalse);
    expect(m.remainingMs(99 * min, c), 5 * min);
  });

  test('reset, laps, subject and JSON round trip', () {
    var s = const TimerState(mode: TimerMode.stopwatch).start(0);
    s = s.lap(30000).lap(90000).withSubject('maths');
    expect(s.laps, [30000, 90000]);
    final back = TimerState.decode(s.encode());
    expect(back.mode, TimerMode.stopwatch);
    expect(back.running, isTrue);
    expect(back.laps, [30000, 90000]);
    expect(back.subjectId, 'maths');
    expect(back.elapsedMs(120000), 120000);
    final r = s.reset();
    expect(r.isIdle, isTrue);
    expect(r.laps, isEmpty);
    expect(TimerState.decode('garbage').isIdle, isTrue);
  });

  test('clock formatting', () {
    expect(clockText(25 * min), '25:00');
    expect(clockText(1), '00:01'); // remaining rounds up
    expect(stopwatchText(3599999), '59:59'); // elapsed rounds down
    expect(stopwatchText(3600000 + 61000), '1:01:01');
  });

  test('countdown status and D:H:M:S', () {
    const h = 3600000;
    expect(countdownStatus(10 * 24 * h, 0), CountdownStatus.calm);
    expect(countdownStatus(6 * 24 * h, 0), CountdownStatus.warning);
    expect(countdownStatus(47 * h, 0), CountdownStatus.critical);
    expect(countdownStatus(0, 1), CountdownStatus.done);
    expect(dhms(2 * 24 * h + 3 * h + 4 * min + 5000, 0), (2, 3, 4, 5));
    expect(dhms(0, 5000), (0, 0, 0, 0));
  });
}
