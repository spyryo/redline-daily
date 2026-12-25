import 'package:flutter_test/flutter_test.dart';
import 'package:redline_daily/data/models.dart';
import 'package:redline_daily/domain/dates.dart';
import 'package:redline_daily/domain/habit_logic.dart';
import 'package:redline_daily/domain/repeat_rule.dart';

LocalDate d(String s) => LocalDate.parse(s);
Iterable<LocalDate> days(List<String> s) => s.map(d);

void main() {
  group('RepeatRule', () {
    test('JSON round trip and labels', () {
      for (final (r, label) in [
        (const Daily(), 'DAILY'),
        (Weekdays({1, 3, 5}), 'MON WED FRI'),
        (const WeeklyCount(3), '3/WEEK'),
        (MonthDays({15}), '15TH'),
        (MonthDays({1, 22}), '1ST 22ND'),
        (const MonthlyCount(4), '4/MONTH'),
      ]) {
        final back = RepeatRule.decode(r.encode());
        expect(back.label, label);
        expect(back.runtimeType, r.runtimeType);
      }
    });

    test('bad JSON falls back to daily', () {
      expect(RepeatRule.decode('nonsense'), isA<Daily>());
      expect(RepeatRule.decode('{"kind":"weekdays","days":[]}'), isA<Daily>());
    });

    test('weekdays due only on their days', () {
      final r = Weekdays({1, 3, 5});
      expect(r.isDueOn(d('2026-12-07')), isTrue); // Mon
      expect(r.isDueOn(d('2026-12-08')), isFalse); // Tue
    });

    test('31st falls on the last day of shorter months', () {
      final r = MonthDays({31});
      expect(r.isDueOn(d('2026-02-28')), isTrue);
      expect(r.isDueOn(d('2026-04-30')), isTrue);
      expect(r.isDueOn(d('2026-04-29')), isFalse);
      expect(r.isDueOn(d('2026-05-30')), isFalse);
      expect(r.isDueOn(d('2026-05-31')), isTrue);
    });

    test('periods follow the week start', () {
      final p = periodOf(
        const WeeklyCount(2),
        d('2026-12-06'),
        DateTime.monday,
      );
      expect('${p.start} ${p.end}', '2026-11-30 2026-12-06');
      final s = periodOf(
        const WeeklyCount(2),
        d('2026-12-06'),
        DateTime.sunday,
      );
      expect('${s.start} ${s.end}', '2026-12-06 2026-12-12');
      final m = periodOf(const MonthlyCount(2), d('2028-02-10'), 1);
      expect('${m.start} ${m.end}', '2028-02-01 2028-02-29');
    });
  });

  group('goals', () {
    test('check, count and timed (seconds vs minutes target)', () {
      expect(goalMet(GoalType.check, 1, 1), isTrue);
      expect(goalMet(GoalType.count, 5, 4), isFalse);
      expect(goalMet(GoalType.count, 5, 5), isTrue);
      expect(goalMet(GoalType.timed, 30, 1799), isFalse);
      expect(goalMet(GoalType.timed, 30, 1800), isTrue);
      expect(goalProgress(GoalType.count, 4, 1), 0.25);
      expect(goalProgress(GoalType.count, 4, 9), 1);
    });
  });

  group('daily streaks', () {
    final start = d('2026-12-01');
    test('consecutive days; today pending does not break', () {
      final h = HabitHistory(
        rule: const Daily(),
        start: start,
        completed: days(['2026-12-03', '2026-12-04', '2026-12-05']),
      );
      final s = h.streak(d('2026-12-06'));
      expect(s.current, 3);
      expect(s.best, 3);
      expect(s.unit, 'D');
    });
    test('a missed day breaks the current streak; best remembered', () {
      final h = HabitHistory(
        rule: const Daily(),
        start: start,
        completed: days([
          '2026-12-01',
          '2026-12-02',
          '2026-12-03',
          '2026-12-05',
          '2026-12-06',
        ]),
      );
      final s = h.streak(d('2026-12-06'));
      expect(s.current, 2);
      expect(s.best, 3);
    });
    test('yesterday missed and today not done is zero', () {
      final h = HabitHistory(
        rule: const Daily(),
        start: start,
        completed: days(['2026-12-04']),
      );
      expect(h.streak(d('2026-12-06')).current, 0);
    });
    test('weekday rule skips off days', () {
      // Mon Wed Fri: Mon 30 Nov, Wed 2, Fri 4 done; Sat 5 / Sun 6 not due.
      final h = HabitHistory(
        rule: Weekdays({1, 3, 5}),
        start: d('2026-11-30'),
        completed: days(['2026-11-30', '2026-12-02', '2026-12-04']),
      );
      expect(h.streak(d('2026-12-06')).current, 3);
      expect(h.streak(d('2026-12-07')).current, 3); // Mon pending
      expect(h.streak(d('2026-12-08')).current, 0); // Mon missed
    });
    test('days before the start date never count', () {
      final h = HabitHistory(
        rule: const Daily(),
        start: d('2026-12-05'),
        completed: days(['2026-12-01', '2026-12-05']),
      );
      expect(h.streak(d('2026-12-05')).current, 1);
    });
  });

  group('quota streaks', () {
    test('3/WEEK counts weeks met; current week pending', () {
      final h = HabitHistory(
        rule: const WeeklyCount(3),
        start: d('2026-11-16'),
        completed: days([
          '2026-11-16', '2026-11-18', '2026-11-20', // week of 16th: met
          '2026-11-23', '2026-11-24', '2026-11-29', // week of 23rd: met
          '2026-12-01', // this week: 1/3 so far
        ]),
      );
      final s = h.streak(d('2026-12-02'));
      expect(s.current, 2);
      expect(s.best, 2);
      expect(s.unit, 'W');
    });
    test('shows on TODAY until quota met, and on the day it was ticked', () {
      final h = HabitHistory(
        rule: const WeeklyCount(2),
        start: d('2026-11-30'),
        completed: days(['2026-11-30', '2026-12-01']),
      );
      expect(h.isDueToday(d('2026-12-01')), isTrue); // ticked today
      expect(h.isDueToday(d('2026-12-02')), isFalse); // quota met
      expect(h.isDueToday(d('2026-12-07')), isTrue); // new week
    });
    test('first partial period has a scaled quota', () {
      // Starts Saturday: 2 of 7 days live, 3/WEEK -> ceil(3*2/7) = 1.
      final h = HabitHistory(
        rule: const WeeklyCount(3),
        start: d('2026-12-05'),
        completed: days(['2026-12-05']),
      );
      expect(h.streak(d('2026-12-06')).current, 1);
    });
  });

  group('completion rate', () {
    test('daily over 7 days, today excluded until done', () {
      final h = HabitHistory(
        rule: const Daily(),
        start: d('2026-11-01'),
        completed: days([
          '2026-11-30',
          '2026-12-01',
          '2026-12-02',
          '2026-12-03',
          '2026-12-04',
        ]),
      );
      // window 30 Nov..6 Dec, today 6 Dec pending -> 5/6
      expect(h.completionRate(d('2026-12-06'), 7), closeTo(5 / 6, 1e-9));
    });
    test('null before anything is due', () {
      final h = HabitHistory(
        rule: const Daily(),
        start: d('2026-12-10'),
        completed: const [],
      );
      expect(h.completionRate(d('2026-12-06'), 7), isNull);
    });
  });
}
