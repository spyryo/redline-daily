import '../data/models.dart';
import 'dates.dart';
import 'repeat_rule.dart';

/// Whether an entry value meets the habit's daily goal (spec 6.1).
/// Values: check = 1, count = N, timed = seconds.
bool goalMet(GoalType type, int target, int value) => switch (type) {
  GoalType.check => value >= 1,
  GoalType.count => value >= target,
  GoalType.timed => value >= target * 60,
};

/// The entry value that exactly meets the daily goal.
int goalValue(GoalType type, int target) => switch (type) {
  GoalType.check => 1,
  GoalType.count => target,
  GoalType.timed => target * 60,
};

/// 0..1 progress of a value toward the daily goal.
double goalProgress(GoalType type, int target, int value) {
  final goal = goalValue(type, target);
  if (goal <= 0) return 1;
  return (value / goal).clamp(0.0, 1.0);
}

/// Streak summary for one habit.
class StreakInfo {
  const StreakInfo({
    required this.current,
    required this.best,
    required this.unit,
  });
  final int current;
  final int best;

  /// `D` days, `W` weeks or `M` months (quota rules count periods).
  final String unit;
}

/// Everything the streak and rate maths needs about one habit.
class HabitHistory {
  HabitHistory({
    required this.rule,
    required this.start,
    required Iterable<LocalDate> completed,
    this.weekStart = DateTime.monday,
  }) : completed = completed.toSet();

  final RepeatRule rule;
  final LocalDate start;
  final Set<LocalDate> completed;
  final int weekStart;

  bool _done(LocalDate d) => completed.contains(d);

  int _doneIn(Period p) =>
      completed.where((d) => p.contains(d) && !d.isBefore(start)).length;

  /// The quota for a period, scaled down if the habit started mid-period.
  int _quotaFor(Period p) {
    final q = quotaOf(rule);
    if (!start.isAfter(p.start)) return q;
    final total = p.end.daysSince(p.start) + 1;
    final live = p.end.daysSince(start) + 1;
    return (q * live / total).ceil().clamp(1, q);
  }

  bool _periodMet(Period p) => _doneIn(p) >= _quotaFor(p);

  /// Due today, i.e. should appear on the TODAY list.
  bool isDueToday(LocalDate today) {
    if (today.isBefore(start)) return false;
    if (!rule.isQuota) return rule.isDueOn(today);
    // Quota rules: show until the period's quota is met, and keep showing
    // on a day it was ticked so it can be unticked.
    final p = periodOf(rule, today, weekStart);
    return !_periodMet(p) || _done(today);
  }

  StreakInfo streak(LocalDate today) {
    if (rule.isQuota) return _periodStreak(today);
    return _dayStreak(today);
  }

  StreakInfo _dayStreak(LocalDate today) {
    // Current: walk back over due days. Today pending does not break it.
    var current = 0;
    var d = today;
    if (rule.isDueOn(d) && !_done(d)) d = d.addDays(-1);
    while (!d.isBefore(start)) {
      if (rule.isDueOn(d)) {
        if (!_done(d)) break;
        current++;
      }
      d = d.addDays(-1);
    }
    // Best: walk forward from the start.
    var best = 0, run = 0;
    for (var x = start; !x.isAfter(today); x = x.addDays(1)) {
      if (!rule.isDueOn(x)) continue;
      if (_done(x)) {
        run++;
        if (run > best) best = run;
      } else if (x != today) {
        run = 0;
      }
    }
    return StreakInfo(current: current, best: best, unit: 'D');
  }

  StreakInfo _periodStreak(LocalDate today) {
    final unit = rule is MonthlyCount ? 'M' : 'W';
    var p = periodOf(rule, today, weekStart);
    var current = 0;
    if (_periodMet(p)) current++;
    p = p.previous(rule, weekStart);
    while (!p.end.isBefore(start)) {
      if (!_periodMet(p)) break;
      current++;
      p = p.previous(rule, weekStart);
    }
    var best = 0, run = 0;
    var q = periodOf(rule, start, weekStart);
    final now = periodOf(rule, today, weekStart);
    while (!q.start.isAfter(now.start)) {
      if (_periodMet(q)) {
        run++;
        if (run > best) best = run;
      } else if (q.start != now.start) {
        run = 0;
      }
      q = periodOf(rule, q.end.addDays(1), weekStart);
    }
    return StreakInfo(current: current, best: best, unit: unit);
  }

  /// Completion rate over the last [days] days ending today, 0..1, or null
  /// when nothing was due yet. Today only counts once it is done.
  double? completionRate(LocalDate today, int days) {
    final from = today.addDays(-(days - 1));
    final lo = from.isBefore(start) ? start : from;
    if (lo.isAfter(today)) return null;
    if (!rule.isQuota) {
      var due = 0, done = 0;
      for (var d = lo; !d.isAfter(today); d = d.addDays(1)) {
        if (!rule.isDueOn(d)) continue;
        if (d == today && !_done(d)) continue;
        due++;
        if (_done(d)) done++;
      }
      return due == 0 ? null : done / due;
    }
    var periods = 0, met = 0;
    var p = periodOf(rule, lo, weekStart);
    final now = periodOf(rule, today, weekStart);
    while (!p.start.isAfter(now.start)) {
      final isCurrent = p.start == now.start;
      final ok = _periodMet(p);
      if (!isCurrent || ok) {
        periods++;
        if (ok) met++;
      }
      p = periodOf(rule, p.end.addDays(1), weekStart);
    }
    return periods == 0 ? null : met / periods;
  }
}
