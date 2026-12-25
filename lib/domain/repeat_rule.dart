import 'dart:convert';

import 'dates.dart';

/// When a habit is due (spec 6.1). Stored as JSON in `habits.repeat`.
///
/// Two families:
/// * day rules ([Daily], [Weekdays], [MonthDays]) are due on specific days;
///   a streak counts consecutive due days completed.
/// * quota rules ([WeeklyCount], [MonthlyCount]) need N completions per
///   week or month, on any days; the habit shows every day of the period
///   until the quota is met, and a streak counts consecutive periods met.
sealed class RepeatRule {
  const RepeatRule();

  bool get isQuota => this is WeeklyCount || this is MonthlyCount;

  /// Day rules: due on [d]. Quota rules: [d] lies in an open period.
  bool isDueOn(LocalDate d);

  Map<String, Object> toJson();
  String encode() => jsonEncode(toJson());

  /// Short chip label, e.g. `DAILY`, `MON WED FRI`, `3/WEEK`, `15TH`.
  String get label;

  static RepeatRule decode(String json) {
    try {
      final m = jsonDecode(json);
      if (m is Map) {
        List<int> ints(Object? v) => v is List
            ? [
                for (final x in v)
                  if (x is int) x,
              ]
            : const [];
        int count(Object? v) => v is int && v > 0 ? v : 1;
        switch (m['kind']) {
          case 'weekdays':
            final d = ints(m['days']).where((x) => x >= 1 && x <= 7).toSet();
            if (d.isNotEmpty) return Weekdays(d);
          case 'weekly':
            return WeeklyCount(count(m['count']).clamp(1, 7));
          case 'monthdays':
            final d = ints(m['days']).where((x) => x >= 1 && x <= 31).toSet();
            if (d.isNotEmpty) return MonthDays(d);
          case 'monthly':
            return MonthlyCount(count(m['count']).clamp(1, 31));
        }
      }
    } on FormatException {
      // fall through
    }
    return const Daily();
  }
}

class Daily extends RepeatRule {
  const Daily();
  @override
  bool isDueOn(LocalDate d) => true;
  @override
  Map<String, Object> toJson() => {'kind': 'daily'};
  @override
  String get label => 'DAILY';
}

const weekdayNames = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];

/// Specific weekdays (1 = Monday ... 7 = Sunday).
class Weekdays extends RepeatRule {
  Weekdays(Set<int> days) : days = Set.unmodifiable(days);
  final Set<int> days;
  @override
  bool isDueOn(LocalDate d) => days.contains(d.weekday);
  @override
  Map<String, Object> toJson() => {
    'kind': 'weekdays',
    'days': days.toList()..sort(),
  };
  @override
  String get label {
    final s = days.toList()..sort();
    if (s.length == 7) return 'DAILY';
    return s.map((d) => weekdayNames[d - 1]).join(' ');
  }
}

/// Specific dates of the month. A date past the month's end (e.g. 31 in
/// April) falls on the month's last day.
class MonthDays extends RepeatRule {
  MonthDays(Set<int> days) : days = Set.unmodifiable(days);
  final Set<int> days;
  @override
  bool isDueOn(LocalDate d) {
    if (days.contains(d.day)) return true;
    final last = d.daysInMonth;
    return d.day == last && days.any((x) => x > last);
  }

  @override
  Map<String, Object> toJson() => {
    'kind': 'monthdays',
    'days': days.toList()..sort(),
  };
  @override
  String get label => (days.toList()..sort()).map(ordinal).join(' ');
}

class WeeklyCount extends RepeatRule {
  const WeeklyCount(this.count);
  final int count;
  @override
  bool isDueOn(LocalDate d) => true;
  @override
  Map<String, Object> toJson() => {'kind': 'weekly', 'count': count};
  @override
  String get label => '$count/WEEK';
}

class MonthlyCount extends RepeatRule {
  const MonthlyCount(this.count);
  final int count;
  @override
  bool isDueOn(LocalDate d) => true;
  @override
  Map<String, Object> toJson() => {'kind': 'monthly', 'count': count};
  @override
  String get label => '$count/MONTH';
}

String ordinal(int n) {
  final suffix = (n % 100 >= 11 && n % 100 <= 13)
      ? 'TH'
      : switch (n % 10) {
          1 => 'ST',
          2 => 'ND',
          3 => 'RD',
          _ => 'TH',
        };
  return '$n$suffix';
}

/// A quota period: a week or a month, inclusive bounds.
class Period {
  const Period(this.start, this.end);
  final LocalDate start, end;
  bool contains(LocalDate d) => !d.isBefore(start) && !d.isAfter(end);
  Period previous(RepeatRule rule, int weekStart) =>
      periodOf(rule, start.addDays(-1), weekStart);
  @override
  String toString() => '$start..$end';
}

/// The quota period containing [d] (week from [weekStart], or month).
Period periodOf(RepeatRule rule, LocalDate d, int weekStart) {
  if (rule is MonthlyCount) {
    final s = d.startOfMonth;
    return Period(s, LocalDate(s.year, s.month, s.daysInMonth));
  }
  final s = d.startOfWeek(weekStart);
  return Period(s, s.addDays(6));
}

int quotaOf(RepeatRule rule) => switch (rule) {
  WeeklyCount(:final count) => count,
  MonthlyCount(:final count) => count,
  _ => 1,
};
