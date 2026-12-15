import 'package:flutter_test/flutter_test.dart';
import 'package:redline_daily/domain/dates.dart';
import 'package:redline_daily/domain/habit_logic.dart';
import 'package:redline_daily/domain/rank.dart';
import 'package:redline_daily/domain/repeat_rule.dart';
import 'package:redline_daily/domain/stats.dart';

LocalDate d(String s) => LocalDate.parse(s);
StyleInputs inputs({
  double? c7 = 1,
  double? c30 = 1,
  int streak = 30,
  int study = 600,
  int target = 600,
  double? att = 90,
  int attTarget = 75,
}) => StyleInputs(
  consistency7: c7,
  consistency30: c30,
  overallStreak: streak,
  weeklyStudyMinutes: study,
  weeklyStudyTarget: target,
  attendancePercent: att,
  attendanceTargetPercent: attTarget,
);

void main() {
  group('rank constants', () {
    test('weights sum to 1', () {
      expect(
        kWeightConsistency7 +
            kWeightConsistency30 +
            kWeightStreak +
            kWeightStudy +
            kWeightAttendance,
        closeTo(1, 1e-12),
      );
    });
    test('thresholds from the spec table', () {
      final m = {
        0: 'D',
        19: 'D',
        20: 'C',
        39: 'C',
        40: 'B',
        59: 'B',
        60: 'A',
        79: 'A',
        80: 'S',
        94: 'S',
        95: 'SSS',
        100: 'SSS',
      };
      m.forEach((score, label) => expect(Rank.forScore(score).label, label));
      expect(Rank.forScore(94.99).label, 'S'); // floors, never rounds up
    });
  });

  group('style score', () {
    test('perfect inputs give 100 / SSS', () {
      final s = computeStyleScore(inputs());
      expect(s.score, closeTo(100, 1e-9));
      expect(s.rank, Rank.sss);
      expect(s.toNext, 1);
    });
    test('each part uses its weight', () {
      final s = computeStyleScore(
        inputs(c7: 0.5, c30: 0.5, streak: 15, study: 300, att: 37.5),
      );
      // 50*.5 + 20*.5 + 15*.5 + 10*.5 + 5*.5 = 50
      expect(s.score, closeTo(50, 1e-9));
      expect(s.rank, Rank.b);
      expect(s.toNext, closeTo(0.5, 1e-9));
    });
    test('bonuses are capped at 1', () {
      final s = computeStyleScore(
        inputs(c7: 0, c30: 0, streak: 90, study: 5000),
      );
      expect(s.parts['STREAK'], closeTo(15, 1e-9));
      expect(s.parts['STUDY'], closeTo(10, 1e-9));
    });
    test('documented choices: nothing due, no target, no attendance', () {
      final s = computeStyleScore(
        inputs(c7: null, c30: null, streak: 0, study: 0, target: 0, att: null),
      );
      expect(s.parts['C7'], 0);
      expect(s.parts['STUDY'], 10);
      expect(s.parts['ATTEND'], 5);
      expect(s.rank, Rank.d);
    });
  });

  group('consistency', () {
    final today = d('2026-12-07');
    test('daily: today pending excluded', () {
      final h = HabitHistory(
        rule: const Daily(),
        start: d('2026-11-01'),
        completed: [for (var i = 1; i <= 6; i++) today.addDays(-i)],
      );
      expect(consistency([h], today, 7), 1);
      final h2 = HabitHistory(
        rule: const Daily(),
        start: d('2026-11-01'),
        completed: [today.addDays(-1)],
      );
      expect(consistency([h2], today, 7), closeTo(1 / 6, 1e-9));
    });
    test('mixes habits and returns null when nothing due', () {
      expect(consistency([], today, 7), isNull);
      final a = HabitHistory(
        rule: const Daily(),
        start: d('2026-12-01'),
        completed: [d('2026-12-01'), d('2026-12-02')],
      );
      final b = HabitHistory(
        rule: Weekdays({DateTime.monday}),
        start: d('2026-12-01'),
        completed: const [],
      );
      // a: 6 due (1..6 Dec), 2 done; b: no Monday before today in window.
      expect(consistency([a, b], today, 7), closeTo(2 / 6, 1e-9));
    });
    test('quota: a met past week counts fully', () {
      final h = HabitHistory(
        rule: const WeeklyCount(2),
        start: d('2026-11-01'),
        completed: [d('2026-11-30'), d('2026-12-02')],
      );
      // Window 1..7 Dec: last week (30 Nov - 6 Dec) has 6 of 7 days inside,
      // need 2*6/7; done 1 inside (2 Dec) -> 1 / 1.714; current week: none.
      expect(consistency([h], today, 7), closeTo(1 / (2 * 6 / 7), 1e-9));
    });
  });

  group('overall streak', () {
    final today = d('2026-12-07');
    test('all due habits done; nothing-due days do not break it', () {
      final a = HabitHistory(
        rule: const Daily(),
        start: d('2026-12-01'),
        completed: [for (var i = 1; i <= 6; i++) d('2026-12-0$i')],
      );
      final b = HabitHistory(
        rule: Weekdays({DateTime.saturday}),
        start: d('2026-12-01'),
        completed: [d('2026-12-05')],
      );
      final s = overallStreaks([a, b], today);
      expect(s.current, 6); // today pending
      expect(s.best, 6);
    });
    test('a missed day breaks it and the old run is kept in history', () {
      final a = HabitHistory(
        rule: const Daily(),
        start: d('2026-11-25'),
        completed: [
          d('2026-11-25'), d('2026-11-26'), d('2026-11-27'), // run of 3
          d('2026-12-05'), d('2026-12-06'), d('2026-12-07'),
        ],
      );
      final s = overallStreaks([a], today);
      expect(s.current, 3);
      expect(s.best, 3);
      expect(s.runs.map((r) => '${r.start}..${r.end}:${r.length}'), [
        '2026-12-05..2026-12-07:3',
        '2026-11-25..2026-11-27:3',
      ]);
    });
    test('one habit undone means the day is missed', () {
      final a = HabitHistory(
        rule: const Daily(),
        start: d('2026-12-05'),
        completed: [d('2026-12-05'), d('2026-12-06')],
      );
      final b = HabitHistory(
        rule: const Daily(),
        start: d('2026-12-05'),
        completed: [d('2026-12-05')],
      );
      expect(overallStreaks([a, b], today).current, 0);
      expect(overallDay([a, b], d('2026-12-06'), today), DayState.missed);
      expect(overallDay([a, b], today, today), DayState.pending);
    });
  });

  test('day ratio for the heatmap', () {
    final a = HabitHistory(
      rule: const Daily(),
      start: d('2026-12-01'),
      completed: [d('2026-12-02')],
    );
    final b = HabitHistory(
      rule: const Daily(),
      start: d('2026-12-01'),
      completed: const [],
    );
    expect(dayRatio([a, b], d('2026-12-02')), 0.5);
    expect(dayRatio([a, b], d('2026-11-30')), isNull);
  });
}
