import '../data/models.dart';
import 'dates.dart';

/// Attendance maths (spec 6.3):
/// `percent = PRESENT / (PRESENT + ABSENT)`; EXCUSED and HOLIDAY are
/// excluded, and records on configured weekly off-days do not count.
class AttendanceSummary {
  const AttendanceSummary({
    required this.present,
    required this.absent,
    required this.excused,
    required this.holiday,
    required this.target,
  });

  final int present, absent, excused, holiday;

  /// Target as a fraction, e.g. 0.75.
  final double target;

  int get counted => present + absent;

  /// 0..100, or null when there is nothing to count yet.
  double? get percent => counted == 0 ? null : present / counted * 100;

  bool get belowTarget {
    final p = percent;
    return p != null && p / 100 < target - 1e-9;
  }

  /// Absences still allowed while staying at or above target.
  /// `P / (P + A + k) >= t`  =>  `k <= P / t - P - A`.
  int get canMiss {
    if (target <= 0) return 1 << 30;
    final k = (present / target - present - absent + 1e-9).floor();
    return k < 0 ? 0 : k;
  }

  /// Consecutive PRESENT days needed to reach target, or null if the
  /// target is unreachable (100% with an absence on record).
  /// `(P + n) / (P + A + n) >= t`  =>  `n >= (t (P + A) - P) / (1 - t)`.
  int? get needInARow {
    if (!belowTarget) return 0;
    if (target >= 1) return null;
    final n = ((target * counted - present) / (1 - target) - 1e-9).ceil();
    return n < 0 ? 0 : n;
  }

  static AttendanceSummary of(
    Iterable<AttendanceDay> days, {
    required double target,
    Set<int> offDays = const {},
  }) {
    var p = 0, a = 0, e = 0, h = 0;
    for (final d in days) {
      if (offDays.contains(d.date.weekday)) continue;
      switch (d.status) {
        case AttendanceStatus.present:
          p++;
        case AttendanceStatus.absent:
          a++;
        case AttendanceStatus.excused:
          e++;
        case AttendanceStatus.holiday:
          h++;
      }
    }
    return AttendanceSummary(
      present: p,
      absent: a,
      excused: e,
      holiday: h,
      target: target,
    );
  }
}

/// One row of the weekly or monthly report.
class AttendanceBucket {
  const AttendanceBucket(this.start, this.summary);
  final LocalDate start;
  final AttendanceSummary summary;
}

List<AttendanceBucket> weeklyReport(
  List<AttendanceDay> days, {
  required double target,
  Set<int> offDays = const {},
  int weekStart = DateTime.monday,
}) => _bucket(days, (d) => d.startOfWeek(weekStart), target, offDays);

List<AttendanceBucket> monthlyReport(
  List<AttendanceDay> days, {
  required double target,
  Set<int> offDays = const {},
}) => _bucket(days, (d) => d.startOfMonth, target, offDays);

List<AttendanceBucket> _bucket(
  List<AttendanceDay> days,
  LocalDate Function(LocalDate) keyOf,
  double target,
  Set<int> offDays,
) {
  final groups = <LocalDate, List<AttendanceDay>>{};
  for (final d in days) {
    groups.putIfAbsent(keyOf(d.date), () => []).add(d);
  }
  final keys = groups.keys.toList()..sort();
  return [
    for (final k in keys)
      AttendanceBucket(
        k,
        AttendanceSummary.of(groups[k]!, target: target, offDays: offDays),
      ),
  ];
}
