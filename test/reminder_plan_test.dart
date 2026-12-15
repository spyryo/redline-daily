import 'package:flutter_test/flutter_test.dart';
import 'package:redline_daily/domain/dates.dart';
import 'package:redline_daily/domain/reminder_plan.dart';

const _text = ReminderText(
  habitTitle: 'H',
  taskTitle: 'T',
  summaryTitle: 'S',
  summaryBody: _body,
);
String _body(int h, int t) => '$h/$t';

void main() {
  final now = DateTime(2026, 12, 7, 10, 0); // Monday 10:00
  final today = LocalDate.of(now);

  test('habit reminders skip past times, done days and non-due days', () {
    final plan = planReminders(
      now: now,
      days: 3,
      habits: [
        HabitReminderSource(
          name: 'run',
          minutes: [9 * 60], // 09:00: today already past
          isDue: (_) => true,
          isDone: (_) => false,
        ),
        HabitReminderSource(
          name: 'read',
          minutes: [21 * 60],
          isDue: (d) => d != today.addDays(1),
          isDone: (d) => d == today.addDays(2),
        ),
      ],
      tasks: const [],
      text: _text,
    );
    expect(plan.map((r) => '${r.body}@${r.at.day}:${r.at.hour}').toList(), [
      'read@7:21',
      'run@8:9',
      'run@9:9',
    ]);
  });

  test('tasks and daily summary', () {
    final plan = planReminders(
      now: now,
      days: 1,
      habits: [
        HabitReminderSource(
          name: 'x',
          isDue: (_) => true,
          isDone: (_) => false,
        ),
      ],
      tasks: [
        TaskReminderSource(
          title: 'a',
          date: today,
          minutes: [11 * 60],
          done: false,
        ),
        TaskReminderSource(
          title: 'b',
          date: today,
          minutes: [12 * 60],
          done: true,
        ),
        TaskReminderSource(title: 'c', date: today, done: false),
      ],
      text: _text,
      summaryMinute: 20 * 60,
    );
    expect(plan.map((r) => '${r.title}:${r.body}').toList(), ['T:a', 'S:1/2']);
  });

  test('toggles off keep only the summary', () {
    final plan = planReminders(
      now: now,
      days: 1,
      habits: [
        HabitReminderSource(
          name: 'x',
          minutes: [23 * 60],
          isDue: (_) => true,
          isDone: (_) => false,
        ),
      ],
      tasks: const [],
      text: _text,
      habitsOn: false,
      summaryMinute: 22 * 60,
    );
    expect(plan.single.title, 'S');
  });

  test('several times per habit, de-duplicated and sorted', () {
    final plan = planReminders(
      now: now,
      days: 1,
      habits: [
        HabitReminderSource(
          id: 'h1',
          name: 'water',
          minutes: [18 * 60, 12 * 60, 18 * 60],
          isDue: (_) => true,
          isDone: (_) => false,
        ),
      ],
      tasks: const [],
      text: _text,
    );
    expect(plan.map((r) => r.at.hour).toList(), [12, 18]);
    expect(plan.first.payload, 'habit:h1');
    expect(plan.first.actionable, isTrue);
  });

  test('evening nudge only when a live streak is undone', () {
    List<ReminderSpec> run({required int streak, required bool done}) =>
        planReminders(
          now: now,
          days: 1,
          habits: [
            HabitReminderSource(
              name: 'run',
              isDue: (_) => true,
              isDone: (_) => done,
              streak: streak,
            ),
          ],
          tasks: const [],
          text: ReminderText(
            habitTitle: 'H',
            taskTitle: 'T',
            summaryTitle: 'S',
            summaryBody: _body,
            nudgeTitle: 'N',
            nudgeBody: (n) => n.join('+'),
          ),
          nudgeMinute: 20 * 60,
        );
    expect(run(streak: 3, done: false).single.body, 'run');
    expect(run(streak: 3, done: false).single.actionable, isFalse);
    expect(run(streak: 0, done: false), isEmpty);
    expect(run(streak: 3, done: true), isEmpty);
  });

  test('minute lists parse and format', () {
    expect(parseMinuteList(''), isEmpty);
    expect(parseMinuteList('19:30, 07:00'), [420, 1170]);
    expect(parseMinuteList('7:00;7:00'), [420]);
    expect(parseMinuteList('25:00'), isNull);
    expect(parseMinuteList('07:00, x'), isNull);
    expect(formatMinuteList([420, 1170]), '07:00, 19:30');
  });

  test('payload round trip', () {
    expect(parseReminderPayload('task:abc'), (ReminderKind.task, 'abc'));
    expect(parseReminderPayload('summary'), (ReminderKind.summary, null));
    expect(parseReminderPayload('bogus:1'), isNull);
  });
}
