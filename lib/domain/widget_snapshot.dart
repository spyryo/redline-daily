/// What the Android home-screen widgets show, as plain JSON. The next seven
/// days are included so a widget that wakes up tomorrow shows tomorrow's
/// habits, not yesterday's ticks.
library;

import 'dates.dart';

class WidgetHabit {
  const WidgetHabit({
    required this.id,
    required this.name,
    required this.done,
    required this.canUntick,
  });
  final String id, name;
  final bool done;

  /// Only simple check habits can be unticked from a widget; unticking a
  /// counted one would throw its partial count away.
  final bool canUntick;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'done': done,
    'undo': canUntick,
  };
}

class WidgetSnapshot {
  const WidgetSnapshot({
    required this.rank,
    required this.score,
    required this.toNext,
    required this.level,
    required this.streak,
    required this.remark,
    required this.focusToday,
    required this.focusMinutes,
    required this.days,
    this.timerLabel,
    this.timerEndsAtMs,
    this.timerStartedAtMs,
  });

  final String rank, remark;
  final int score, level, streak;
  final double toNext;

  /// The day [focusMinutes] belongs to.
  final LocalDate focusToday;
  final int focusMinutes;
  final Map<LocalDate, List<WidgetHabit>> days;

  /// Set while the timer runs: counts down to the end, or up from the start.
  final String? timerLabel;
  final int? timerEndsAtMs, timerStartedAtMs;

  Map<String, Object?> toJson() => {
    'v': 1,
    'rank': rank,
    'score': score,
    'toNext': (toNext * 100).round(),
    'level': level,
    'streak': streak,
    'remark': remark,
    'focusDay': focusToday.key,
    'focusMin': focusMinutes,
    'timerLabel': timerLabel,
    'timerEnds': timerEndsAtMs,
    'timerStarted': timerStartedAtMs,
    'days': {
      for (final e in days.entries)
        e.key.key: [for (final h in e.value) h.toJson()],
    },
  };
}

/// A tick made on a widget while the app was not running.
class WidgetTick {
  const WidgetTick(this.habitId, this.date, this.done);
  final String habitId;
  final LocalDate date;
  final bool done;

  static WidgetTick? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'], date = raw['date'], done = raw['done'];
    if (id is! String || date is! String || done is! bool) return null;
    try {
      return WidgetTick(id, LocalDate.parse(date), done);
    } on FormatException {
      return null;
    }
  }
}
