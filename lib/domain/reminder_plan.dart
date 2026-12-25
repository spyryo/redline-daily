import 'dates.dart';

/// What a reminder points at, so notification actions (DONE / SNOOZE) can
/// find it again. Encoded as the notification payload.
enum ReminderKind { habit, task, summary, nudge, recap }

/// One reminder to show at a local wall-clock time.
class ReminderSpec {
  const ReminderSpec(
    this.at,
    this.title,
    this.body, {
    this.kind = ReminderKind.summary,
    this.targetId,
  });
  final DateTime at;
  final String title, body;
  final ReminderKind kind;

  /// Habit or task id for [ReminderKind.habit] / [ReminderKind.task].
  final String? targetId;

  /// `habit:<id>`, `task:<id>`, `summary`, `nudge` or `recap`.
  String get payload => targetId == null ? kind.name : '${kind.name}:$targetId';

  /// Whether the notification gets SNOOZE / DONE buttons.
  bool get actionable =>
      targetId != null &&
      (kind == ReminderKind.habit || kind == ReminderKind.task);

  @override
  bool operator ==(Object other) =>
      other is ReminderSpec &&
      other.at == at &&
      other.title == title &&
      other.body == body &&
      other.kind == kind &&
      other.targetId == targetId;
  @override
  int get hashCode => Object.hash(at, title, body, kind, targetId);
  @override
  String toString() => 'ReminderSpec($at, $title, $payload)';
}

/// Parses a payload written by [ReminderSpec.payload].
(ReminderKind, String?)? parseReminderPayload(String? payload) {
  if (payload == null || payload.isEmpty) return null;
  final i = payload.indexOf(':');
  final name = i < 0 ? payload : payload.substring(0, i);
  final kind = ReminderKind.values.where((k) => k.name == name).firstOrNull;
  if (kind == null) return null;
  return (kind, i < 0 ? null : payload.substring(i + 1));
}

/// Sorted, de-duplicated minutes in 0..1439.
List<int> normalizeMinutes(Iterable<int?> minutes) {
  final s = <int>{
    for (final m in minutes)
      if (m != null && m >= 0 && m < 24 * 60) m,
  };
  return s.toList()..sort();
}

/// Parses `07:00, 19:30` into minutes. Returns null when any part is not a
/// valid HH:MM; an empty string is an empty list.
List<int>? parseMinuteList(String text) {
  final parts = text
      .split(RegExp(r'[,;\s]+'))
      .where((p) => p.isNotEmpty)
      .toList();
  final out = <int>[];
  for (final p in parts) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(p);
    if (m == null) return null;
    final h = int.parse(m[1]!), mm = int.parse(m[2]!);
    if (h > 23 || mm > 59) return null;
    out.add(h * 60 + mm);
  }
  return normalizeMinutes(out);
}

String formatMinuteList(List<int> minutes) => minutes
    .map(
      (m) =>
          '${(m ~/ 60).toString().padLeft(2, '0')}:'
          '${(m % 60).toString().padLeft(2, '0')}',
    )
    .join(', ');

/// What the planner needs to know about a habit.
class HabitReminderSource {
  const HabitReminderSource({
    this.id,
    required this.name,
    required this.isDue,
    this.minutes = const [],
    required this.isDone,
    this.streak = 0,
  });
  final String? id;
  final String name;

  /// Minutes after local midnight; empty: counts in the summary only.
  final List<int> minutes;
  final bool Function(LocalDate) isDue;
  final bool Function(LocalDate) isDone;

  /// Current streak; above zero the evening nudge can warn about it.
  final int streak;
}

class TaskReminderSource {
  const TaskReminderSource({
    this.id,
    required this.title,
    required this.date,
    this.minutes = const [],
    required this.done,
  });
  final String? id;
  final String title;
  final LocalDate date;

  /// Empty: no reminder, but the task still counts in the daily summary.
  final List<int> minutes;
  final bool done;
}

/// Labels so the domain layer stays free of UI strings.
class ReminderText {
  const ReminderText({
    required this.habitTitle,
    required this.taskTitle,
    required this.summaryTitle,
    required this.summaryBody,
    this.nudgeTitle = '',
    this.recapWeekTitle = '',
    this.recapMonthTitle = '',
    this.recapBody = '',
    this.nudgeBody = _noBody,
  });
  final String habitTitle, taskTitle, summaryTitle, nudgeTitle;
  final String recapWeekTitle, recapMonthTitle, recapBody;
  final String Function(int habits, int tasks) summaryBody;

  /// Names of the habits whose streak is at risk.
  final String Function(List<String> names) nudgeBody;

  static String _noBody(List<String> _) => '';
}

/// Sunday 19:00 and the 1st at 10:00.
const kRecapWeekMinute = 19 * 60, kRecapMonthMinute = 10 * 60;

/// Max reminders kept scheduled (Android allows ~500 alarms per app).
const kMaxReminders = 64;

/// Plans every reminder from [now] over the next [days] days, soonest
/// first. Past times, done habits and done tasks are skipped.
///
/// [summaryMinute]: the morning plan (habits and tasks due that day).
/// [nudgeMinute]: the evening STREAK AT RISK warning, only on days where a
/// due, undone habit has a live streak.
List<ReminderSpec> planReminders({
  required DateTime now,
  required List<HabitReminderSource> habits,
  required List<TaskReminderSource> tasks,
  required ReminderText text,
  bool habitsOn = true,
  bool tasksOn = true,
  int? summaryMinute,
  int? nudgeMinute,
  bool recapsOn = false,
  int days = 7,
}) {
  final today = LocalDate.of(now);
  DateTime at(LocalDate d, int m) =>
      DateTime(d.year, d.month, d.day, m ~/ 60, m % 60);
  final out = <ReminderSpec>[];
  for (var i = 0; i < days; i++) {
    final d = today.addDays(i);
    var dueHabits = 0;
    final atRisk = <String>[];
    for (final h in habits) {
      if (!h.isDue(d)) continue;
      if (h.isDone(d)) continue;
      dueHabits++;
      if (h.streak > 0) atRisk.add(h.name);
      if (!habitsOn) continue;
      for (final m in normalizeMinutes(h.minutes)) {
        out.add(
          ReminderSpec(
            at(d, m),
            text.habitTitle,
            h.name,
            kind: ReminderKind.habit,
            targetId: h.id,
          ),
        );
      }
    }
    var dueTasks = 0;
    for (final t in tasks) {
      if (t.date != d || t.done) continue;
      dueTasks++;
      if (!tasksOn) continue;
      for (final m in normalizeMinutes(t.minutes)) {
        out.add(
          ReminderSpec(
            at(d, m),
            text.taskTitle,
            t.title,
            kind: ReminderKind.task,
            targetId: t.id,
          ),
        );
      }
    }
    if (summaryMinute != null && dueHabits + dueTasks > 0) {
      out.add(
        ReminderSpec(
          at(d, summaryMinute),
          text.summaryTitle,
          text.summaryBody(dueHabits, dueTasks),
        ),
      );
    }
    if (recapsOn) {
      for (final (due, minute, title) in [
        (d.weekday == DateTime.sunday, kRecapWeekMinute, text.recapWeekTitle),
        (d.day == 1, kRecapMonthMinute, text.recapMonthTitle),
      ]) {
        if (!due) continue;
        out.add(
          ReminderSpec(
            at(d, minute),
            title,
            text.recapBody,
            kind: ReminderKind.recap,
          ),
        );
      }
    }
    if (nudgeMinute != null && atRisk.isNotEmpty) {
      out.add(
        ReminderSpec(
          at(d, nudgeMinute),
          text.nudgeTitle,
          text.nudgeBody(atRisk),
          kind: ReminderKind.nudge,
        ),
      );
    }
  }
  out.removeWhere((r) => !r.at.isAfter(now));
  out.sort((a, b) => a.at.compareTo(b.at));
  return out.length > kMaxReminders ? out.sublist(0, kMaxReminders) : out;
}
