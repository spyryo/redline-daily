/// Plain domain models. The UI only ever sees these, never Drift rows.
library;

import '../domain/dates.dart';
import '../domain/reminder_plan.dart' show normalizeMinutes;

/// Fields shared by every synced record.
class Meta {
  const Meta({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.deviceId,
  });

  final String id;
  final int createdAt, updatedAt;
  final int? deletedAt;
  final String deviceId;

  bool get isDeleted => deletedAt != null;
}

enum GoalType { check, count, timed }

class Habit {
  const Habit({
    this.id,
    required this.name,
    this.note,
    this.accent = 'primary',
    this.icon = 'check',
    required this.repeat,
    this.goalType = GoalType.check,
    this.goalTarget = 1,
    required this.startDate,
    this.endDate,
    this.archived = false,
    this.reminderMinute,
    this.extraReminders = const [],
    this.sortOrder = 0,
  });

  /// Null for a habit that has not been saved yet.
  final String? id;
  final String name;
  final String? note;
  final String accent;
  final String icon;

  /// Repeat rule as JSON text (parsed by the domain layer in Stage 4).
  final String repeat;
  final GoalType goalType;
  final int goalTarget;
  final LocalDate startDate;

  /// Last day it is due; null runs forever.
  final LocalDate? endDate;
  final bool archived;
  final int? reminderMinute;

  /// Reminder times after the first one.
  final List<int> extraReminders;
  final int sortOrder;

  /// Every reminder time, sorted.
  List<int> get reminderMinutes =>
      normalizeMinutes([reminderMinute, ...extraReminders]);

  Habit copyWith({
    String? id,
    String? name,
    String? note,
    String? accent,
    String? icon,
    String? repeat,
    GoalType? goalType,
    int? goalTarget,
    LocalDate? startDate,
    bool? archived,
    int? reminderMinute,
    List<int>? extraReminders,
    int? sortOrder,
  }) => Habit(
    id: id ?? this.id,
    name: name ?? this.name,
    note: note ?? this.note,
    accent: accent ?? this.accent,
    icon: icon ?? this.icon,
    repeat: repeat ?? this.repeat,
    goalType: goalType ?? this.goalType,
    goalTarget: goalTarget ?? this.goalTarget,
    startDate: startDate ?? this.startDate,
    endDate: endDate,
    archived: archived ?? this.archived,
    reminderMinute: reminderMinute ?? this.reminderMinute,
    extraReminders: extraReminders ?? this.extraReminders,
    sortOrder: sortOrder ?? this.sortOrder,
  );
}

class HabitEntry {
  const HabitEntry({
    required this.id,
    required this.habitId,
    required this.date,
    required this.value,
    required this.completed,
    required this.atUtc,
  });

  final String id;
  final String habitId;
  final LocalDate date;
  final int value;
  final bool completed;
  final int atUtc;
}

class PlannerTask {
  const PlannerTask({
    this.id,
    required this.title,
    this.note,
    this.date,
    this.startMinute,
    this.endMinute,
    this.priority = 2,
    this.done = false,
    this.doneAtUtc,
    this.skipped = false,
    this.subjectId,
    this.repeat,
    this.reminderMinute,
    this.extraReminders = const [],
    this.sortOrder = 0,
  });

  final String? id;
  final String title;
  final String? note;
  final LocalDate? date;
  final int? startMinute, endMinute;

  /// 1 (highest) to 3.
  final int priority;
  final bool done;
  final int? doneAtUtc;

  /// Deliberately not done; never set together with [done].
  final bool skipped;

  /// Still waiting to be done.
  bool get open => !done && !skipped;
  final String? subjectId;
  final String? repeat;
  final int? reminderMinute;
  final List<int> extraReminders;
  final int sortOrder;

  List<int> get reminderMinutes =>
      normalizeMinutes([reminderMinute, ...extraReminders]);

  PlannerTask copyWith({
    String? id,
    String? title,
    String? note,
    LocalDate? date,
    int? startMinute,
    int? endMinute,
    int? priority,
    bool? done,
    int? doneAtUtc,
    String? subjectId,
    int? sortOrder,
  }) => PlannerTask(
    id: id ?? this.id,
    title: title ?? this.title,
    note: note ?? this.note,
    date: date ?? this.date,
    startMinute: startMinute ?? this.startMinute,
    endMinute: endMinute ?? this.endMinute,
    priority: priority ?? this.priority,
    done: done ?? this.done,
    doneAtUtc: doneAtUtc ?? this.doneAtUtc,
    skipped: skipped,
    subjectId: subjectId ?? this.subjectId,
    repeat: repeat,
    reminderMinute: reminderMinute,
    extraReminders: extraReminders,
    sortOrder: sortOrder ?? this.sortOrder,
  );
}

class Subject {
  const Subject({
    this.id,
    required this.name,
    this.accent = 'info',
    this.archived = false,
  });
  final String? id;
  final String name;
  final String accent;
  final bool archived;
}

enum StudyMode { pomodoro, stopwatch }

class StudySession {
  const StudySession({
    this.id,
    required this.subjectId,
    required this.mode,
    required this.startUtc,
    this.endUtc,
    required this.accumulatedMs,
    required this.date,
  });

  final String? id;
  final String subjectId;
  final StudyMode mode;
  final int startUtc;
  final int? endUtc;
  final int accumulatedMs;

  /// Local day the session started on.
  final LocalDate date;
}

class ExamTarget {
  const ExamTarget({
    this.id,
    required this.name,
    required this.targetUtc,
    this.note,
  });
  final String? id;
  final String name;
  final int targetUtc;
  final String? note;
}

enum AttendanceStatus { present, absent, excused, holiday }

class AttendanceDay {
  const AttendanceDay({required this.date, required this.status});
  final LocalDate date;
  final AttendanceStatus status;
}

class RankSnapshot {
  const RankSnapshot({
    required this.date,
    required this.score,
    required this.rank,
  });
  final LocalDate date;
  final double score;
  final String rank;
}

/// One logged number (see domain/metrics.dart).
class Measurement {
  const Measurement({
    required this.metric,
    required this.date,
    required this.value,
  });
  final String metric;
  final LocalDate date;
  final double value;
}
