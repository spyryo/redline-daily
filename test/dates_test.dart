import 'package:flutter_test/flutter_test.dart';
import 'package:redline_daily/domain/dates.dart';

void main() {
  group('LocalDate', () {
    test('parses and formats yyyy-MM-dd', () {
      final d = LocalDate.parse('2026-03-09');
      expect(d.key, '2026-03-09');
      expect(() => LocalDate.parse('2026-02-30'), throwsFormatException);
      expect(() => LocalDate.parse('26-3-9'), throwsFormatException);
    });

    test('day arithmetic crosses month, year and leap day', () {
      expect(LocalDate.parse('2026-12-31').addDays(1).key, '2027-01-01');
      expect(LocalDate.parse('2028-02-28').addDays(1).key, '2028-02-29');
      expect(LocalDate.parse('2026-03-01').addDays(-1).key, '2026-02-28');
      expect(
        LocalDate.parse('2027-01-01').daysSince(LocalDate.parse('2026-01-01')),
        365,
      );
    });

    test('arithmetic is exact across DST-change days', () {
      // EU DST starts 2026-03-29, US 2026-03-08: a day is still one day.
      var d = LocalDate.parse('2026-03-01');
      for (var i = 0; i < 40; i++) {
        d = d.addDays(1);
      }
      expect(d.key, '2026-04-10');
      expect(
        LocalDate.parse('2026-11-02').daysSince(LocalDate.parse('2026-10-25')),
        8,
      );
    });

    test('week and month helpers', () {
      final wed = LocalDate.parse('2026-12-09');
      expect(wed.weekday, DateTime.wednesday);
      expect(wed.startOfWeek().key, '2026-12-07'); // Monday
      expect(wed.startOfWeek(DateTime.sunday).key, '2026-12-06');
      expect(LocalDate.parse('2028-02-10').daysInMonth, 29);
      expect(wed.startOfMonth.key, '2026-12-01');
    });

    test('string keys sort chronologically', () {
      final list = [
        '2026-10-02',
        '2026-09-30',
        '2027-01-01',
      ].map(LocalDate.parse).toList()..sort();
      expect(list.map((d) => d.key), [
        '2026-09-30',
        '2026-10-02',
        '2027-01-01',
      ]);
    });
  });

  group('Clock bucketing', () {
    test('midnight rollover: 23:59:59 and 00:00:00 are different days', () {
      final c = FakeClock(DateTime.utc(2026, 12, 6, 23, 59, 59));
      expect(c.today().key, '2026-12-06');
      c.advance(const Duration(seconds: 1));
      expect(c.today().key, '2026-12-07');
    });

    test('the local day depends on the zone at write time', () {
      final instant = DateTime.utc(2026, 12, 6, 22, 30);
      expect(FakeClock(instant).today().key, '2026-12-06');
      expect(
        FakeClock(
          instant,
          offset: const Duration(hours: 5, minutes: 30),
        ).today().key,
        '2026-12-07',
      ); // India
      expect(
        FakeClock(instant, offset: const Duration(hours: -8)).today().key,
        '2026-12-06',
      ); // US Pacific
    });
  });
}
