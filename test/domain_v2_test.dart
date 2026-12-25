import 'package:flutter_test/flutter_test.dart';
import 'package:redline_daily/data/models.dart';
import 'package:redline_daily/domain/dates.dart';
import 'package:redline_daily/domain/habit_logic.dart';
import 'package:redline_daily/domain/progression.dart';
import 'package:redline_daily/domain/rank.dart';
import 'package:redline_daily/domain/repeat_rule.dart';
import 'package:redline_daily/domain/report.dart';
import 'package:redline_daily/domain/stats.dart';
import 'package:redline_daily/domain/widget_snapshot.dart';

LocalDate d(String s) => LocalDate.parse(s);
HabitHistory daily(String start, List<String> done) => HabitHistory(
  rule: RepeatRule.decode('{"kind":"daily"}'),
  start: d(start),
  completed: done.map(d),
);
StudySession ses(String day, int min, [String id = 'a']) => StudySession(
  subjectId: id,
  mode: StudyMode.stopwatch,
  startUtc: 0,
  accumulatedMs: min * 60000,
  date: d(day),
);

void main() {
  group('levels', () {
    test('level 1 takes 100 XP, each next one 50 more', () {
      expect(levelFor(0).level, 1);
      expect(levelFor(99).level, 1);
      expect(levelFor(100).level, 2);
      expect(levelFor(249).level, 2);
      expect(levelFor(250).level, 3);
      expect(levelFor(175).progress, 0.5);
    });
    test('xp adds up', () {
      expect(xpFor(habitsDone: 3, focusMinutes: 25, presentDays: 2), 65);
    });
    test('remark is stable for a day and exists for every rank and day', () {
      for (final r in Rank.values) {
        for (var i = -400; i < 400; i++) {
          expect(rankRemark(r, d('2026-06-01').addDays(i)), isNotEmpty);
        }
      }
    });
  });

  group('streakSeries', () {
    test('grows, breaks to 0, and today pending does not break it', () {
      final h = [
        daily('2026-12-01', ['2026-12-01', '2026-12-02', '2026-12-04']),
      ];
      expect(streakSeries(h, d('2026-12-05'), 5), [1, 2, 0, 1, 1]);
    });
    test('counts the part of the streak before the window', () {
      final h = [
        daily('2026-12-01', ['2026-12-01', '2026-12-02', '2026-12-03']),
      ];
      expect(streakSeries(h, d('2026-12-03'), 2), [2, 3]);
    });
    test('no habits is flat zero', () {
      expect(streakSeries(const [], d('2026-12-03'), 3), [0, 0, 0]);
    });
  });

  group('report', () {
    PeriodReport week({
      List<HabitHistory>? h,
      List<StudySession>? s,
    }) => PeriodReport.build(
      kind: PeriodKind.week,
      from: d('2026-12-28'),
      to: d('2027-01-03'),
      today: d('2027-01-03'),
      habits: h ?? const [],
      sessions: s ?? const [],
      labels: const {'a': 'MATHS', 'b': 'PHYSICS'},
      attendance: [
        AttendanceDay(date: d('2026-12-28'), status: AttendanceStatus.present),
        AttendanceDay(date: d('2026-12-29'), status: AttendanceStatus.absent),
        AttendanceDay(date: d('2026-12-20'), status: AttendanceStatus.absent),
      ],
    );

    test('adds up a week that crosses the year', () {
      final r = week(
        h: [
          daily('2026-12-28', ['2026-12-28', '2026-12-29', '2027-01-01']),
        ],
        s: [
          ses('2026-12-31', 30),
          ses('2027-01-01', 60, 'b'),
          ses('2026-12-25', 45),
          ses('2027-01-04', 99),
        ],
      );
      expect(r.dayPercent, [100, 100, 0, 0, 100, 0, 0]);
      expect((r.done, r.due), (3, 6)); // today is open, not counted against
      expect(r.focusMs, 90 * 60000);
      expect(r.prevFocusMs, 45 * 60000);
      expect(r.sessions, 2);
      expect(r.topLabel, 'PHYSICS');
      expect(r.bestRun, 2);
      expect(r.attendancePercent, 50);
      expect(r.isEmpty, isFalse);
    });
    test('days still to come are 0, not missed', () {
      final r = PeriodReport.build(
        kind: PeriodKind.week,
        from: d('2026-12-21'),
        to: d('2026-12-27'),
        today: d('2026-12-22'),
        habits: [
          daily('2026-12-21', ['2026-12-21', '2026-12-22']),
        ],
        sessions: const [],
      );
      expect(r.percent, 100);
      expect(r.dayPercent, [100, 100, 0, 0, 0, 0, 0]);
    });
    test('an untouched period is empty', () {
      final r = PeriodReport.build(
        kind: PeriodKind.month,
        from: d('2026-02-01'),
        to: d('2026-02-28'),
        today: d('2026-03-01'),
        habits: [daily('2026-01-01', const [])],
        sessions: const [],
      );
      expect(r.isEmpty, isTrue);
      expect(r.percent, 0);
      expect(r.dayPercent, hasLength(28));
    });
    test('periodAround and titles', () {
      expect(periodAround(PeriodKind.week, d('2027-01-01')), (
        d('2026-12-28'),
        d('2027-01-03'),
      ));
      expect(periodAround(PeriodKind.month, d('2028-02-10')), (
        d('2028-02-01'),
        d('2028-02-29'),
      ));
      expect(
        periodTitle(PeriodKind.week, d('2026-12-28'), d('2027-01-03')),
        '28 DEC - 3 JAN',
      );
      expect(
        periodTitle(PeriodKind.week, d('2026-12-14'), d('2026-12-20')),
        '14 - 20 DEC',
      );
      expect(hoursText(0), '0M');
      expect(hoursText(3900000), '1H 05M');
    });
  });

  group('recaps', () {
    List<PeriodKind> kinds(String day, {String? w, String? m}) => [
      for (final r in dueRecaps(d(day), seenWeek: w, seenMonth: m)) r.kind,
    ];
    test('Sunday brings the week ending that day, once', () {
      final r = dueRecaps(d('2026-12-20')).single; // a Sunday
      expect((r.from, r.to), (d('2026-12-14'), d('2026-12-20')));
      expect(kinds('2026-12-20', w: r.key), isEmpty);
      expect(kinds('2026-12-26', w: r.key), isEmpty);
      expect(kinds('2026-12-27', w: r.key), [PeriodKind.week]);
    });
    test('a missed Sunday is shown on the next launch', () {
      expect(kinds('2026-12-23', w: '2026-12-13'), [PeriodKind.week]);
    });
    test('the 1st brings the month before, also across the year', () {
      final r = dueRecaps(d('2027-01-01'), seenWeek: '2026-12-27').single;
      expect(r.kind, PeriodKind.month);
      expect((r.from, r.to), (d('2026-12-01'), d('2026-12-31')));
      expect(kinds('2027-01-02', w: '2026-12-27', m: r.key), isEmpty);
    });
    test('no stale monthly recap in the middle of a month', () {
      expect(kinds('2026-12-15', w: '2026-12-13'), isEmpty);
    });
  });

  test('widget ticks: bad data is ignored', () {
    expect(
      WidgetTick.tryParse({
        'id': 'x',
        'date': '2026-12-24',
        'done': true,
      })?.done,
      isTrue,
    );
    expect(
      WidgetTick.tryParse({'id': 'x', 'date': 'nope', 'done': true}),
      isNull,
    );
    expect(WidgetTick.tryParse('x'), isNull);
  });
}
