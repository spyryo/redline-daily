/// Weekly and monthly reports, and when to show them as recaps. Pure maths
/// over the stored records, so every number can be re-derived.
library;

import '../data/models.dart';
import 'dates.dart';
import 'habit_logic.dart';
import 'stats.dart';

enum PeriodKind { week, month }

class PeriodReport {
  const PeriodReport({
    required this.kind,
    required this.from,
    required this.to,
    required this.done,
    required this.due,
    required this.prevPercent,
    required this.focusMs,
    required this.prevFocusMs,
    required this.sessions,
    required this.dayPercent,
    required this.dayFocusMs,
    required this.present,
    required this.absent,
    required this.tasksDone,
    required this.bestRun,
    required this.topLabel,
    required this.topLabelMs,
    required this.bestDay,
    required this.rank,
  });

  final PeriodKind kind;

  /// Both inclusive.
  final LocalDate from, to;
  final int done, due;
  final int prevPercent;
  final int focusMs, prevFocusMs, sessions;

  /// One value per day of the period; 0 when nothing happened.
  final List<int> dayPercent, dayFocusMs;
  final int present, absent, tasksDone;

  /// Longest run of complete days inside the period.
  final int bestRun;
  final String? topLabel;
  final int topLabelMs;
  final LocalDate? bestDay;

  /// Last rank recorded in the period.
  final String? rank;

  int get percent => due == 0 ? 0 : (done / due * 100).round();
  int get percentChange => percent - prevPercent;
  int get focusChangeMs => focusMs - prevFocusMs;
  int? get attendancePercent => present + absent == 0
      ? null
      : (present / (present + absent) * 100).round();

  /// Nothing was logged at all, so there is nothing worth showing.
  bool get isEmpty =>
      done == 0 && focusMs == 0 && present + absent == 0 && tasksDone == 0;

  static PeriodReport build({
    required PeriodKind kind,
    required LocalDate from,
    required LocalDate to,
    required LocalDate today,
    required List<HabitHistory> habits,
    required List<StudySession> sessions,
    Map<String, String> labels = const {},
    List<AttendanceDay> attendance = const [],
    List<PlannerTask> tasks = const [],
    List<RankSnapshot> snapshots = const [],
  }) {
    bool inside(LocalDate d) => !d.isBefore(from) && !d.isAfter(to);
    final n = to.daysSince(from) + 1;
    final pct = <int>[], focus = List.filled(n, 0);
    var done = 0, due = 0, run = 0, bestRun = 0, bestPct = 0;
    LocalDate? bestDay;
    for (var i = 0; i < n; i++) {
      final d = from.addDays(i);
      if (d.isAfter(today)) {
        pct.add(0);
        continue;
      }
      final (ok, all) = dayCounts(habits, d);
      // Today is still open: count what is done, not what is left.
      done += ok;
      due += d == today ? ok : all;
      final p = all == 0 ? 0 : (ok / all * 100).round();
      pct.add(p);
      if (p > bestPct) {
        bestPct = p;
        bestDay = d;
      }
      switch (overallDay(habits, d, today)) {
        case DayState.done:
          run++;
          if (run > bestRun) bestRun = run;
        case DayState.missed:
          run = 0;
        case DayState.none || DayState.pending:
          break;
      }
    }

    // The period just before this one, for the comparison.
    final prevTo = from.addDays(-1);
    final prevFrom = kind == PeriodKind.week
        ? from.addDays(-7)
        : prevTo.startOfMonth;
    var pDone = 0, pDue = 0;
    for (var d = prevFrom; !d.isAfter(prevTo); d = d.addDays(1)) {
      final (ok, all) = dayCounts(habits, d);
      pDone += ok;
      pDue += all;
    }

    var focusMs = 0, prevFocus = 0, count = 0;
    final per = <String, int>{};
    for (final s in sessions) {
      if (inside(s.date)) {
        focusMs += s.accumulatedMs;
        count++;
        focus[s.date.daysSince(from)] += s.accumulatedMs;
        final name = labels[s.subjectId];
        if (name != null) per[name] = (per[name] ?? 0) + s.accumulatedMs;
      } else if (!s.date.isBefore(prevFrom) && !s.date.isAfter(prevTo)) {
        prevFocus += s.accumulatedMs;
      }
    }
    String? top;
    for (final e in per.entries) {
      if (top == null || e.value > per[top]!) top = e.key;
    }

    var present = 0, absent = 0;
    for (final a in attendance.where((a) => inside(a.date))) {
      if (a.status == AttendanceStatus.present) present++;
      if (a.status == AttendanceStatus.absent) absent++;
    }
    RankSnapshot? last;
    for (final s in snapshots.where((s) => inside(s.date))) {
      if (last == null || s.date.isAfter(last.date)) last = s;
    }
    return PeriodReport(
      kind: kind,
      from: from,
      to: to,
      done: done,
      due: due,
      prevPercent: pDue == 0 ? 0 : (pDone / pDue * 100).round(),
      focusMs: focusMs,
      prevFocusMs: prevFocus,
      sessions: count,
      dayPercent: pct,
      dayFocusMs: focus,
      present: present,
      absent: absent,
      tasksDone: tasks
          .where((t) => t.done && t.date != null && inside(t.date!))
          .length,
      bestRun: bestRun,
      topLabel: top,
      topLabelMs: top == null ? 0 : per[top]!,
      bestDay: bestDay,
      rank: last?.rank,
    );
  }
}

/// First and last day of the period containing [day].
(LocalDate, LocalDate) periodAround(
  PeriodKind kind,
  LocalDate day, {
  int weekStart = DateTime.monday,
}) {
  if (kind == PeriodKind.week) {
    final s = day.startOfWeek(weekStart);
    return (s, s.addDays(6));
  }
  final s = day.startOfMonth;
  return (s, s.addDays(day.daysInMonth - 1));
}

/// A recap that has not been shown yet. [key] is stored once it has been.
class RecapDue {
  const RecapDue(this.kind, this.from, this.to, this.key);
  final PeriodKind kind;
  final LocalDate from, to;
  final String key;
}

/// Weekly: on Sunday, the seven days ending that Sunday (or on the next
/// launch, if the app stayed closed). Monthly: from the 1st to the 7th, the
/// month before.
List<RecapDue> dueRecaps(
  LocalDate today, {
  String? seenWeek,
  String? seenMonth,
}) {
  final first = today.startOfMonth;
  final sunday = today.addDays(-(today.weekday % 7));
  return [
    if (today.day <= 7 && seenMonth != first.key)
      RecapDue(
        PeriodKind.month,
        first.addDays(-1).startOfMonth,
        first.addDays(-1),
        first.key,
      ),
    if (seenWeek != sunday.key)
      RecapDue(PeriodKind.week, sunday.addDays(-6), sunday, sunday.key),
  ];
}

const _months = [
  'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', //
  'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC',
];

/// `14 - 20 DEC`, `28 DEC - 3 JAN` or `DEC 2026`.
String periodTitle(PeriodKind kind, LocalDate from, LocalDate to) {
  if (kind == PeriodKind.month) {
    return '${_months[from.month - 1]} ${from.year}';
  }
  final end = '${to.day} ${_months[to.month - 1]}';
  return from.month == to.month
      ? '${from.day} - $end'
      : '${from.day} ${_months[from.month - 1]} - $end';
}

/// `6H 05M`; `0M` when nothing.
String hoursText(int ms) {
  final m = ms ~/ 60000;
  return m < 60
      ? '${m}M'
      : '${m ~/ 60}H ${(m % 60).toString().padLeft(2, '0')}M';
}
