import 'dates.dart';
import 'habit_logic.dart';
import 'repeat_rule.dart';

/// Share of due habit-goals completed over the last [days] days ending
/// [today] (spec 7), 0..1, or null when nothing was due. Day rules count
/// each due day; quota rules count their quota, scaled to the part of each
/// period inside the window. Today and the open period only count what is
/// already done, so the day in progress never drags the score down.
double? consistency(List<HabitHistory> habits, LocalDate today, int days) {
  final from = today.addDays(-(days - 1));
  var units = 0.0, done = 0.0;
  for (final h in habits) {
    final lo = from.isBefore(h.start) ? h.start : from;
    if (lo.isAfter(today)) continue;
    if (!h.rule.isQuota) {
      for (var d = lo; !d.isAfter(today); d = d.addDays(1)) {
        if (!h.rule.isDueOn(d)) continue;
        final ok = h.completed.contains(d);
        if (d == today && !ok) continue;
        units++;
        if (ok) done++;
      }
      continue;
    }
    final quota = quotaOf(h.rule);
    var p = periodOf(h.rule, lo, h.weekStart);
    final current = periodOf(h.rule, today, h.weekStart);
    while (!p.start.isAfter(current.start)) {
      final s = p.start.isBefore(lo) ? lo : p.start;
      final e = p.end.isAfter(today) ? today : p.end;
      final periodDays = p.end.daysSince(p.start) + 1;
      final inside = e.daysSince(s) + 1;
      final need = quota * inside / periodDays;
      final got = h.completed
          .where((d) => !d.isBefore(s) && !d.isAfter(e))
          .length
          .toDouble();
      if (p.start == current.start) {
        // Open period: count progress only.
        final g = got > need ? need : got;
        units += g;
        done += g;
      } else {
        units += need;
        done += got > need ? need : got;
      }
      p = periodOf(h.rule, p.end.addDays(1), h.weekStart);
    }
  }
  return units == 0 ? null : done / units;
}

enum DayState { none, done, missed, pending }

/// A day for the overall streak: `done` when at least one day-rule habit
/// was due and all were completed, `missed` when one was left undone,
/// `none` when nothing was due, `pending` for today while still open.
/// Quota habits (N per week/month) have no due day, so they are not part
/// of the overall streak.
DayState overallDay(List<HabitHistory> habits, LocalDate d, LocalDate today) {
  var due = 0, ok = 0;
  for (final h in habits) {
    if (h.rule.isQuota || d.isBefore(h.start) || !h.rule.isDueOn(d)) continue;
    due++;
    if (h.completed.contains(d)) ok++;
  }
  if (due == 0) return DayState.none;
  if (ok == due) return DayState.done;
  return d == today ? DayState.pending : DayState.missed;
}

/// A run of consecutive complete days (days with nothing due are skipped).
class StreakRun {
  const StreakRun(this.start, this.end, this.length);
  final LocalDate start, end;
  final int length;
}

class OverallStreaks {
  const OverallStreaks(this.current, this.best, this.runs);
  final int current, best;

  /// All runs of 2+ days, newest first.
  final List<StreakRun> runs;
}

OverallStreaks overallStreaks(List<HabitHistory> habits, LocalDate today) {
  if (habits.isEmpty) return const OverallStreaks(0, 0, []);
  var first = habits
      .map((h) => h.start)
      .reduce((a, b) => a.isBefore(b) ? a : b);
  final floor = today.addDays(-730);
  if (first.isBefore(floor)) first = floor;
  final runs = <StreakRun>[];
  LocalDate? runStart, runEnd;
  var len = 0;
  void close() {
    if (len >= 2) runs.add(StreakRun(runStart!, runEnd!, len));
    len = 0;
    runStart = null;
  }

  for (var d = first; !d.isAfter(today); d = d.addDays(1)) {
    switch (overallDay(habits, d, today)) {
      case DayState.none:
      case DayState.pending:
        break;
      case DayState.done:
        runStart ??= d;
        runEnd = d;
        len++;
      case DayState.missed:
        close();
    }
  }
  final current = len;
  close();
  final best = runs.fold<int>(current, (m, r) => r.length > m ? r.length : m);
  return OverallStreaks(current, best, runs.reversed.toList());
}

/// Overall completion for one day (0..1) or null when nothing was due;
/// used by the heatmap and the week strip.
double? dayRatio(List<HabitHistory> habits, LocalDate d) {
  var due = 0, ok = 0;
  for (final h in habits) {
    if (h.rule.isQuota || d.isBefore(h.start) || !h.rule.isDueOn(d)) continue;
    due++;
    if (h.completed.contains(d)) ok++;
  }
  // Quota habits add their completions as bonus marks on the day.
  for (final h in habits) {
    if (h.rule.isQuota && h.completed.contains(d)) {
      due++;
      ok++;
    }
  }
  return due == 0 ? null : ok / due;
}

/// Running length of the overall streak at the end of each of the last
/// [days] days (oldest first). Days with nothing due, and today while it is
/// still open, carry the streak over; a missed day drops it to 0.
List<int> streakSeries(List<HabitHistory> habits, LocalDate today, int days) {
  if (days <= 0) return const [];
  final from = today.addDays(-(days - 1));
  if (habits.isEmpty) return List.filled(days, 0);
  var d = habits.map((h) => h.start).reduce((a, b) => a.isBefore(b) ? a : b);
  final floor = today.addDays(-730);
  if (d.isBefore(floor)) d = floor;
  if (d.isAfter(from)) d = from;
  final out = <int>[];
  var len = 0;
  for (; !d.isAfter(today); d = d.addDays(1)) {
    switch (overallDay(habits, d, today)) {
      case DayState.done:
        len++;
      case DayState.missed:
        len = 0;
      case DayState.none || DayState.pending:
        break;
    }
    if (!d.isBefore(from)) out.add(len);
  }
  return out;
}

/// (done, due) for one day, counted like [dayRatio].
(int, int) dayCounts(List<HabitHistory> habits, LocalDate d) {
  var due = 0, ok = 0;
  for (final h in habits) {
    final done = h.completed.contains(d);
    if (h.rule.isQuota) {
      if (done) {
        due++;
        ok++;
      }
      continue;
    }
    if (d.isBefore(h.start) || !h.rule.isDueOn(d)) continue;
    due++;
    if (done) ok++;
  }
  return (ok, due);
}
