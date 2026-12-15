import 'package:flutter_test/flutter_test.dart';
import 'package:redline_daily/data/models.dart';
import 'package:redline_daily/domain/attendance_math.dart';
import 'package:redline_daily/domain/dates.dart';

AttendanceDay a(String d, AttendanceStatus s) =>
    AttendanceDay(date: LocalDate.parse(d), status: s);

const p = AttendanceStatus.present,
    x = AttendanceStatus.absent,
    e = AttendanceStatus.excused,
    h = AttendanceStatus.holiday;

void main() {
  test('percent = P / (P + A); excused and holiday excluded', () {
    final s = AttendanceSummary.of([
      a('2026-12-01', p),
      a('2026-12-02', p),
      a('2026-12-03', p),
      a('2026-12-04', x),
      a('2026-12-07', e),
      a('2026-12-08', h),
    ], target: 0.75);
    expect(s.percent, 75);
    expect(s.belowTarget, isFalse);
    expect(s.excused, 1);
    expect(s.holiday, 1);
  });

  test('no counted days gives null percent', () {
    final s = AttendanceSummary.of([a('2026-12-01', h)], target: 0.75);
    expect(s.percent, isNull);
    expect(s.canMiss, 0);
  });

  test('off-days are ignored entirely', () {
    // 2026-12-06 is a Sunday.
    final s = AttendanceSummary.of(
      [a('2026-12-06', x), a('2026-12-07', p)],
      target: 0.75,
      offDays: {DateTime.sunday},
    );
    expect(s.percent, 100);
  });

  test('can miss: 9P 1A at 75% -> 2 more (9/12 = 75%)', () {
    final s = const AttendanceSummary(
      present: 9,
      absent: 1,
      excused: 0,
      holiday: 0,
      target: 0.75,
    );
    expect(s.canMiss, 2);
    expect(9 / (9 + 1 + 2), greaterThanOrEqualTo(0.75));
    expect(9 / (9 + 1 + 3), lessThan(0.75));
  });

  test('need in a row: 5P 5A at 75% -> 10 (15/20)', () {
    final s = const AttendanceSummary(
      present: 5,
      absent: 5,
      excused: 0,
      holiday: 0,
      target: 0.75,
    );
    expect(s.belowTarget, isTrue);
    expect(s.needInARow, 10);
    expect((5 + 9) / (10 + 9), lessThan(0.75));
  });

  test('exact boundaries and 100% target', () {
    expect(
      const AttendanceSummary(
        present: 3,
        absent: 1,
        excused: 0,
        holiday: 0,
        target: 0.75,
      ).canMiss,
      0,
    );
    expect(
      const AttendanceSummary(
        present: 3,
        absent: 1,
        excused: 0,
        holiday: 0,
        target: 1,
      ).needInARow,
      isNull,
    );
    expect(
      const AttendanceSummary(
        present: 4,
        absent: 0,
        excused: 0,
        holiday: 0,
        target: 1,
      ).canMiss,
      0,
    );
  });

  test('weekly and monthly buckets', () {
    final days = [
      a('2026-11-30', p), a('2026-12-01', x), // week of 30 Nov
      a('2026-12-07', p), // week of 7 Dec
    ];
    final w = weeklyReport(days, target: 0.75);
    expect(w.map((b) => '${b.start}:${b.summary.percent}'), [
      '2026-11-30:50.0',
      '2026-12-07:100.0',
    ]);
    final m = monthlyReport(days, target: 0.75);
    expect(m.map((b) => '${b.start}:${b.summary.counted}'), [
      '2026-11-01:1',
      '2026-12-01:2',
    ]);
  });
}
