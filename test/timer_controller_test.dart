import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:redline_daily/data/db/database.dart';
import 'package:redline_daily/data/models.dart';
import 'package:redline_daily/data/providers.dart';
import 'package:redline_daily/domain/dates.dart';
import 'package:redline_daily/domain/timer_engine.dart';
import 'package:redline_daily/features/timer/timer_controller.dart';

const min = 60000;

void main() {
  late AppDatabase db;
  late FakeClock clock;
  late ProviderContainer box;
  late String subject;

  Future<ProviderContainer> make({TimerState? initial}) async {
    final data = await DataLayer.open(db, clock: clock);
    final c = ProviderContainer(
      overrides: [
        ...data.overrides,
        if (initial != null)
          initialTimerStateProvider.overrideWithValue(initial),
      ],
    );
    subject = await c
        .read(studyRepositoryProvider)
        .saveSubject(const Subject(name: 'MATHS'));
    return c;
  }

  Future<List<StudySession>> sessions() => box
      .read(studyRepositoryProvider)
      .watchSessions(const LocalDate(2000, 1, 1), const LocalDate(2100, 1, 1))
      .first;

  setUp(() async {
    db = AppDatabase.memory();
    clock = FakeClock(DateTime.utc(2026, 12, 7, 9));
  });
  tearDown(() async {
    box.dispose();
    await db.close();
  });

  test(
    'a full focus round saves a 25 min session and moves to the break',
    () async {
      box = await make();
      final ctl = box.read(timerControllerProvider.notifier);
      ctl.selectSubject(subject);
      ctl.start();
      clock.advance(const Duration(minutes: 25));
      ctl.checkNow();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final s = box.read(timerControllerProvider);
      expect(s.phase, Phase.shortBreak);
      expect(s.running, isFalse); // auto-advance off by default
      final saved = await sessions();
      expect(saved.single.accumulatedMs, 25 * min);
      expect(saved.single.subjectId, subject);
      expect(saved.single.date.key, '2026-12-07');
    },
  );

  test(
    'a round that ended while the app was closed completes on restore',
    () async {
      final start = DateTime.utc(2026, 12, 7, 9).millisecondsSinceEpoch;
      clock.advance(const Duration(hours: 2)); // app was closed meanwhile
      box = await make(
        initial: TimerState(
          running: true,
          startedAtMs: start,
          sessionStartMs: start,
          subjectId: null,
        ),
      );
      box.read(timerControllerProvider.notifier)
        ..selectSubject(subject)
        ..checkNow();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(box.read(timerControllerProvider).phase, Phase.shortBreak);
      // Counted as exactly one focus length, not two hours.
      expect((await sessions()).single.accumulatedMs, 25 * min);
    },
  );

  test('stopwatch: stop and save; a mis-tap is not saved', () async {
    box = await make();
    final ctl = box.read(timerControllerProvider.notifier);
    ctl.setMode(TimerMode.stopwatch);
    ctl.selectSubject(subject);
    ctl.start();
    clock.advance(const Duration(seconds: 9));
    expect(await ctl.stopAndSave(), isFalse);
    ctl.start();
    clock.advance(const Duration(minutes: 3));
    ctl.pause();
    clock.advance(const Duration(minutes: 10)); // paused time not counted
    ctl.start();
    clock.advance(const Duration(minutes: 2));
    expect(await ctl.stopAndSave(), isTrue);
    expect((await sessions()).single.accumulatedMs, 5 * min);
    expect(box.read(timerControllerProvider).isIdle, isTrue);
  });

  test('skipping focus saves the partial session', () async {
    box = await make();
    final ctl = box.read(timerControllerProvider.notifier);
    ctl.selectSubject(subject);
    ctl.start();
    clock.advance(const Duration(minutes: 10));
    await ctl.skip();
    expect((await sessions()).single.accumulatedMs, 10 * min);
    expect(box.read(timerControllerProvider).phase, Phase.shortBreak);
  });

  test('no label: START waits; a label starts it and is reused', () async {
    box = await make();
    final ctl = box.read(timerControllerProvider.notifier)..start();
    expect(box.read(timerControllerProvider).running, isFalse);
    expect(await ctl.startWithLabel('   '), isFalse);
    // Two quick taps start one session.
    final r = await Future.wait([
      ctl.startWithLabel(' maths '),
      ctl.startWithLabel('maths'),
    ]);
    expect(r, [true, false]);
    expect(box.read(timerControllerProvider).subjectId, subject);
    clock.advance(const Duration(seconds: 40));
    await ctl.skip();
    expect((await sessions()).single.accumulatedMs, 40000);
    await ctl.startWithLabel('Gym plan'); // now in the break phase
    final names = await box.read(studyRepositoryProvider).watchSubjects().first;
    expect({for (final s in names) s.name}, {'MATHS', 'GYM PLAN'});
  });

  test('time whose label was deleted is saved, not lost', () async {
    box = await make();
    final ctl = box.read(timerControllerProvider.notifier)
      ..setMode(TimerMode.stopwatch);
    await ctl.startWithLabel('maths');
    await box.read(studyRepositoryProvider).deleteSubject(subject);
    clock.advance(const Duration(minutes: 4));
    final events = <TimerEvent>[];
    final sub = ctl.events.listen(events.add);
    // A double tap on STOP saves it once.
    await Future.wait([ctl.stopAndSave(), ctl.stopAndSave()]);
    await Future<void>.delayed(Duration.zero);
    await sub.cancel();
    expect((await sessions()).single.accumulatedMs, 4 * min);
    expect(events.single.label, 'FOCUS');
    expect(events.single.kind, TimerEventKind.sessionSaved);
  });

  test('state is persisted for the next launch', () async {
    box = await make();
    final ctl = box.read(timerControllerProvider.notifier);
    ctl.selectSubject(subject);
    ctl.start();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final saved = await box
        .read(settingsRepositoryProvider)
        .get(kTimerStateKey);
    final back = TimerState.decode(saved);
    expect(back.running, isTrue);
    expect(back.subjectId, subject);
  });
}
