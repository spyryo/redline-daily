/// Day bucketing (spec 9): every record stores a UTC timestamp plus the
/// local calendar date (`yyyy-MM-dd`) on which it happened, captured at
/// write time. Changing the time zone later never moves a record to another
/// day, and DST changes never break day arithmetic, because [LocalDate] is
/// pure calendar maths with no clock or zone inside it.
library;

/// A calendar day with no time and no zone.
class LocalDate implements Comparable<LocalDate> {
  const LocalDate(this.year, this.month, this.day);

  final int year, month, day;

  /// The local calendar day of [dt] in the zone [dt] is expressed in.
  factory LocalDate.of(DateTime dt) => LocalDate(dt.year, dt.month, dt.day);

  /// Local calendar day for a UTC instant, using the current device zone.
  factory LocalDate.fromUtcMs(int utcMs) => LocalDate.of(
    DateTime.fromMillisecondsSinceEpoch(utcMs, isUtc: true).toLocal(),
  );

  /// Parses `yyyy-MM-dd`. Throws [FormatException] on anything else.
  factory LocalDate.parse(String s) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s);
    if (m == null) throw FormatException('Bad local date', s);
    final d = LocalDate(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
    if (d._utc.month != d.month || d._utc.day != d.day) {
      throw FormatException('Invalid calendar date', s);
    }
    return d;
  }

  // Calendar maths happens on a UTC midnight, which has no DST.
  DateTime get _utc => DateTime.utc(year, month, day);

  static LocalDate _fromUtc(DateTime u) => LocalDate(u.year, u.month, u.day);

  LocalDate addDays(int n) => _fromUtc(_utc.add(Duration(days: n)));

  /// Whole days from [other] to this (positive when this is later).
  int daysSince(LocalDate other) => _utc.difference(other._utc).inDays;

  /// 1 = Monday ... 7 = Sunday.
  int get weekday => _utc.weekday;

  /// First day of the week containing this date. [weekStart] 1 = Monday.
  LocalDate startOfWeek([int weekStart = DateTime.monday]) =>
      addDays(-((weekday - weekStart) % 7));

  LocalDate get startOfMonth => LocalDate(year, month, 1);

  int get daysInMonth => DateTime.utc(year, month + 1, 0).day;

  /// Local midnight at the start of this day, as a [DateTime] in the device
  /// zone (for building the UTC range of a day).
  DateTime get localMidnight => DateTime(year, month, day);

  /// `yyyy-MM-dd`, which also sorts correctly as a string.
  String get key =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}'
      '-${day.toString().padLeft(2, '0')}';

  @override
  String toString() => key;

  @override
  int compareTo(LocalDate o) => key.compareTo(o.key);

  bool isBefore(LocalDate o) => compareTo(o) < 0;
  bool isAfter(LocalDate o) => compareTo(o) > 0;

  @override
  bool operator ==(Object other) =>
      other is LocalDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);
}

/// Injectable time source, so tests can control "now" and the zone offset.
abstract class Clock {
  const Clock();

  /// Current instant in UTC.
  DateTime nowUtc();

  /// Current local wall time.
  DateTime nowLocal();

  int nowUtcMs() => nowUtc().millisecondsSinceEpoch;

  LocalDate today() => LocalDate.of(nowLocal());
}

class SystemClock extends Clock {
  const SystemClock();
  @override
  DateTime nowUtc() => DateTime.now().toUtc();
  @override
  DateTime nowLocal() => DateTime.now();
}

/// Test clock with a fixed instant and a fixed zone offset.
class FakeClock extends Clock {
  FakeClock(this.utc, {this.offset = Duration.zero});

  DateTime utc;
  Duration offset;

  @override
  DateTime nowUtc() => utc;

  /// Local wall time as a "naive" DateTime (fields = local wall clock).
  @override
  DateTime nowLocal() {
    final w = utc.add(offset);
    return DateTime(
      w.year,
      w.month,
      w.day,
      w.hour,
      w.minute,
      w.second,
      w.millisecond,
    );
  }

  void advance(Duration d) => utc = utc.add(d);
}
