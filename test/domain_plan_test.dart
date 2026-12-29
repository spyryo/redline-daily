import 'package:flutter_test/flutter_test.dart';
import 'package:redline_daily/data/models.dart';
import 'package:redline_daily/domain/dates.dart';
import 'package:redline_daily/domain/habit_logic.dart';
import 'package:redline_daily/domain/metrics.dart';
import 'package:redline_daily/domain/planner_logic.dart';
import 'package:redline_daily/domain/repeat_rule.dart';
import 'package:redline_daily/domain/stats.dart';
import 'package:redline_daily/domain/workout.dart';

LocalDate d(String s) => LocalDate.parse(s);

void main() {
  group('workout steps in a note', () {
    test('single steps, repeats, breaks and rpm', () {
      final w = parseWorkout(
        '1. 8 min Z1 (Warm-up: light, finish higher, 80-90 rpm)  //  '
        '2. 2 x [ 20 s Z6 (smooth, 110+ rpm) + 1:40 min Z1 (easy) ]  //  '
        '2 min off bike (stretch)  //  After: 8 min stretches',
      );
      expect(w.map((s) => (s.seconds, s.zone)), [
        (480, 1),
        (20, 6),
        (100, 1),
        (20, 6),
        (100, 1),
        (120, 0),
      ]);
      expect(w[0].cue, 'Warm-up: light, finish higher');
      expect(w[0].rpm, '80-90');
      expect(w[1].rpm, '110+');
      expect(w[2].rpm, '');
    });
    test('ordinary notes have no steps', () {
      for (final n in [
        null,
        '',
        'Plank 3 x 30 s',
        'Back care: every 5 min sit tall for 20 s',
        'Light day, 30 min: 2 easy sets',
        '0 min Z1',
        '3 x [ 5 min Z1 + something odd ]',
      ]) {
        expect(parseWorkout(n), isEmpty, reason: '$n');
      }
    });
    test('note lines split on new lines and on the import separator', () {
      expect(noteLines('a\nb  //  c\r\n\n d '), ['a', 'b', 'c', 'd']);
      expect(noteLines('see https://x.y/z'), ['see https://x.y/z']);
    });
    test('heart-rate ranges', () {
      expect(zoneBpm(1, 173), (null, 138));
      expect(zoneBpm(2, 173), (140, 154));
      expect(zoneBpm(6, 173), isNull);
      expect(zoneBpm(0, 173), isNull);
    });
  });

  group('workout clock', () {
    const run = WorkoutRun(
      taskId: 't',
      title: 'Ride',
      steps: [WorkoutStep(60, 1), WorkoutStep(30, 4), WorkoutStep(60, 1)],
    );
    test('pause, skip and back', () {
      var r = run.resume(0);
      expect(r.at(10000), (0, 50000));
      r = r.pause(10000);
      expect(r.at(99000), (0, 50000));
      r = r.resume(100000).skip(100000);
      expect(r.at(100000), (1, 30000));
      expect(r.riddenMs(105000), 15000);
      expect(r.back(110000).at(110000), (1, 30000));
      expect(r.back(101000).at(101000), (0, 60000));
      expect(r.at(135000), (2, 55000));
      expect(r.finished(189999), isFalse);
      expect(r.finished(190000), isTrue);
      expect(r.at(900000), (2, 0));
    });
    test('survives being stored', () {
      final r = WorkoutRun.tryDecode(run.resume(5).encode())!;
      expect(r.runningSince, 5);
      expect(r.steps[1].zone, 4);
      expect(WorkoutRun.tryDecode('junk'), isNull);
      expect(WorkoutRun.tryDecode(null), isNull);
    });
  });

  test('numbers: limits, commas and the training rule', () {
    expect(Metric.weight.parse('70,4'), 70.4);
    expect(Metric.weight.parse('7000'), isNull);
    expect(Metric.sleep.parse('NaN'), isNull);
    expect(Metric.sleep.withUnit(7), '7 H');
    expect(Metric.effort.withUnit(6), '6/10');
    expect(readiness(), isNull);
    expect(readiness(sleep: 7, soreness: 2), Readiness.go);
    expect(readiness(sleep: 6.4, soreness: 1), Readiness.half);
    expect(readiness(sleep: 8, soreness: 3), Readiness.half);
    expect(readiness(sleep: 5, soreness: 1), Readiness.rest);
    expect(readiness(soreness: 4), Readiness.rest);
  });

  group('habit end date', () {
    HabitHistory h(RepeatRule rule, String end, List<String> done) =>
        HabitHistory(
          rule: rule,
          start: d('2027-03-01'),
          end: d(end),
          completed: done.map(d),
        );
    test('a finished daily habit is not due and loses nothing', () {
      final x = h(const Daily(), '2027-03-05', [
        for (var i = 1; i <= 5; i++) '2027-03-0$i',
      ]);
      expect(x.isDueToday(d('2027-03-05')), isTrue);
      expect(x.isDueToday(d('2027-03-06')), isFalse);
      expect(x.isDueOn(d('2027-03-06')), isFalse);
      expect(x.streak(d('2027-04-20')).current, 5);
      expect(x.streak(d('2027-04-20')).best, 5);
      expect(x.completionRate(d('2027-03-20'), 30), 1);
      expect(x.completionRate(d('2027-06-20'), 7), isNull);
      expect(dayRatio([x], d('2027-03-06')), isNull);
    });
    test('missing the last days still counts as missed', () {
      final x = h(const Daily(), '2027-03-04', ['2027-03-01']);
      expect(x.completionRate(d('2027-03-20'), 30), 0.25);
      expect(x.streak(d('2027-03-20')).current, 0);
    });
    test('a weekly quota that ended is not asked for later weeks', () {
      const rule = WeeklyCount(2);
      final x = h(rule, '2027-03-14', [
        '2027-03-01',
        '2027-03-03',
        '2027-03-08',
        '2027-03-10',
      ]);
      expect(x.isDueToday(d('2027-03-16')), isFalse);
      expect(x.streak(d('2027-04-10')).current, 2);
      expect(x.completionRate(d('2027-04-10'), 60), 1);
    });
  });

  test('skipped tasks leave every group and count but their own', () {
    PlannerTask t(String n, {bool done = false, bool skipped = false}) =>
        PlannerTask(
          id: n,
          title: n,
          date: d('2027-01-02'),
          done: done,
          skipped: skipped,
        );
    final day = [t('a'), t('b', done: true), t('c', skipped: true)];
    final g = groupDay(
      dayTasks: day,
      carriedOver: const [],
      day: d('2027-01-02'),
      today: d('2027-01-02'),
    );
    expect(g.open.single.title, 'a');
    expect(g.done.single.title, 'b');
    expect(g.skipped.single.title, 'c');
    expect(dayCompletion(day), 0.5);
    expect(dayCompletion([t('c', skipped: true)]), isNull);
  });
}
