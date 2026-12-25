import 'package:flutter_test/flutter_test.dart';
import 'package:redline_daily/data/models.dart';
import 'package:redline_daily/domain/dates.dart';
import 'package:redline_daily/domain/planner_logic.dart';

PlannerTask t(
  String title, {
  int? s,
  int? e,
  int p = 2,
  bool done = false,
  String? date,
  int? doneAt,
}) => PlannerTask(
  id: title,
  title: title,
  startMinute: s,
  endMinute: e,
  priority: p,
  done: done,
  doneAtUtc: doneAt,
  date: date == null ? null : LocalDate.parse(date),
);

void main() {
  test('snap, hhmm, move and resize stay on the grid', () {
    expect(snapMinute(9 * 60 + 7), 9 * 60);
    expect(snapMinute(9 * 60 + 8), 9 * 60 + 15);
    expect(hhmm(545), '09:05');
    expect(moveBlock(600, 660, 300), (300, 360));
    expect(moveBlock(600, 660, 100), (kGridStartMinute, kGridStartMinute + 60));
    expect(moveBlock(600, 660, 23 * 60 + 40), (23 * 60, 24 * 60));
    expect(resizeEnd(600, 601), 615);
    expect(resizeEnd(600, 25 * 60), 24 * 60);
  });

  test('non-overlapping blocks get one lane each', () {
    final l = layoutBlocks([t('a', s: 540, e: 600), t('b', s: 600, e: 660)]);
    expect(l.map((b) => '${b.task.title}${b.lane}/${b.lanes}'), [
      'a0/1',
      'b0/1',
    ]);
  });

  test('overlaps share lanes; a later block reuses a freed lane', () {
    final l = layoutBlocks([
      t('a', s: 540, e: 660), // 09:00-11:00
      t('b', s: 570, e: 600), // 09:30-10:00
      t('c', s: 600, e: 630), // 10:00-10:30, b is free again
      t('d', s: 720, e: 780), // separate cluster
    ]);
    final m = {for (final b in l) b.task.title: '${b.lane}/${b.lanes}'};
    expect(m, {'a': '0/2', 'b': '1/2', 'c': '1/2', 'd': '0/1'});
  });

  test('untimed tasks are skipped; missing end means one hour', () {
    final l = layoutBlocks([t('x'), t('y', s: 480)]);
    expect(l.single.end, 540);
  });

  test('day groups: carried only when viewing today, sorted', () {
    final today = LocalDate.parse('2026-12-07');
    final g = groupDay(
      dayTasks: [
        t('late', s: 900),
        t('early', s: 480),
        t('untimed P1', p: 1),
        t('done2', done: true, doneAt: 2),
        t('done1', done: true, doneAt: 1),
      ],
      carriedOver: [
        t('old P3', p: 3, date: '2026-12-05'),
        t('old P1', p: 1, date: '2026-12-05'),
      ],
      day: today,
      today: today,
    );
    expect(g.open.map((x) => x.title), ['early', 'late', 'untimed P1']);
    expect(g.done.map((x) => x.title), ['done1', 'done2']);
    expect(g.carried.map((x) => x.title), ['old P1', 'old P3']);
    final other = groupDay(
      dayTasks: const [],
      carriedOver: [t('old', date: '2026-12-05')],
      day: today.addDays(1),
      today: today,
    );
    expect(other.carried, isEmpty);
  });

  test('day completion', () {
    expect(dayCompletion(const []), isNull);
    expect(dayCompletion([t('a', done: true), t('b')]), 0.5);
  });
}
