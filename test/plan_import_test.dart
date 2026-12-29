import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:redline_daily/data/backup.dart';
import 'package:redline_daily/data/db/database.dart';
import 'package:redline_daily/data/drift_repositories.dart';
import 'package:redline_daily/data/models.dart';
import 'package:redline_daily/data/plan_imports.dart';
import 'package:redline_daily/domain/dates.dart';
import 'package:redline_daily/domain/metrics.dart';
import 'package:redline_daily/domain/workout.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

const _dev = '11111111-2222-4333-8444-555555555555';
LocalDate d(String s) => LocalDate.parse(s);

/// A small plan shaped like an app export: 2 habits, 2 tasks, 1 date.
String plan({String device = 'run-plan-2027'}) {
  Map<String, Object?> sync(String id) => {
    'id': id,
    'created_at': 5000,
    'updated_at': 5000,
    'deleted_at': null,
    'device_id': device,
  };
  Map<String, Object?> habit(String id) => {
    ...sync(id),
    'name': 'Habit $id',
    'icon': 'gym',
    'accent': 'live',
    'repeat': '{"kind":"daily"}',
    'goal_type': 'check',
    'goal_target': 1,
    'start_date': '2027-01-01',
    'note': null,
    'archived': 0,
    'sort_order': 0,
    'reminder_minute': null,
    'reminder_extra': null,
  };
  Map<String, Object?> task(String id, String day) => {
    ...sync(id),
    'title': 'Task $id',
    'note': 'a  //  b',
    'local_date': day,
    'start_minute': null,
    'end_minute': null,
    'priority': 2,
    'done': 0,
    'done_at_utc': null,
    'subject_id': null,
    'repeat': null,
    'reminder_minute': null,
    'reminder_extra': null,
    'sort_order': 0,
  };
  return jsonEncode({
    'format': 'redline-daily',
    'schemaVersion': 2,
    'exportedAtUtc': 5000,
    'tables': {
      'habits': [habit('h1'), habit('h2')],
      'tasks': [task('t1', '2027-01-01'), task('t2', '2027-01-09')],
      'exam_targets': [
        {
          ...sync('x1'),
          'name': 'Race',
          'target_utc': 1801440000000,
          'note': null,
        },
      ],
    },
  });
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  final clock = FakeClock(DateTime.utc(2026, 12, 29, 10));
  late BackupService backup;
  late PlanImports plans;
  late DriftHabitRepository habits;
  late DriftPlannerRepository tasks;
  setUp(() {
    db = AppDatabase.memory();
    backup = BackupService(db, clock);
    plans = PlanImports(db, clock);
    habits = DriftHabitRepository(db, clock, _dev);
    tasks = DriftPlannerRepository(db, clock, _dev);
  });
  tearDown(() => db.close());

  Future<int> live(String t) async =>
      (await db
              .customSelect(
                'SELECT COUNT(*) AS n FROM $t WHERE deleted_at IS NULL',
              )
              .getSingle())
          .read<int>('n');

  test('found, removed whole, undone, and imported again', () async {
    final mine = await habits.saveHabit(
      Habit(
        name: 'Mine',
        repeat: '{"kind":"daily"}',
        startDate: d('2026-12-01'),
      ),
    );
    await habits.setEntry(mine, d('2026-12-05'), value: 1, completed: true);
    await tasks.saveTask(PlannerTask(title: 'My task', date: d('2027-01-01')));
    expect(await plans.watch().first, isEmpty);

    await backup.importJson(plan(), byUser: true);
    // Used for real: a ticked habit, a finished and an edited task.
    await habits.setEntry('h1', d('2027-01-01'), value: 1, completed: true);
    await tasks.setDone('t1', true);

    final p = (await plans.watch().first).single;
    expect(p.name, 'RUN PLAN 2027');
    expect((p.habits, p.tasks, p.done, p.targets), (2, 2, 1, 1));
    expect(p.lastDay, d('2027-01-09'));

    final undo = await plans.remove(p.key);
    expect(await plans.watch().first, isEmpty);
    expect(await live('habits'), 1);
    expect(await live('tasks'), 1);
    expect(await live('habit_entries'), 1, reason: 'my own tick stays');
    expect(await live('exam_targets'), 0);

    clock.advance(const Duration(seconds: 1));
    await plans.restore(undo);
    expect((await plans.watch().first).single.done, 1);
    expect(await live('habit_entries'), 2);

    // A sync must not bring a removed plan back, the user's own file may.
    await plans.remove(p.key);
    await backup.importJson(plan());
    expect(await plans.watch().first, isEmpty);
    clock.advance(const Duration(seconds: 1));
    await backup.importJson(plan(), byUser: true);
    expect((await plans.watch().first).single.tasks, 2);
  });

  test('importing twice keeps what was ticked', () async {
    await backup.importJson(plan(), byUser: true);
    await tasks.setDone('t1', true);
    await backup.importJson(plan(), byUser: true);
    expect((await plans.watch().first).single.done, 1);
  });

  test('one tap gives all its habits an end date', () async {
    await backup.importJson(plan(), byUser: true);
    await plans.setEndDate('run-plan-2027', d('2027-03-31'));
    expect((await plans.watch().first).single.endDate, d('2027-03-31'));
    await plans.setEndDate('run-plan-2027', null);
    expect((await plans.watch().first).single.endDate, isNull);
  });

  test('a plan made with device-like ids still gets a name', () async {
    await backup.importJson(plan(device: _dev), byUser: true);
    expect((await plans.watch().first).single.name, 'IMPORTED PLAN');
  });

  test(
    'an older version syncing in cannot wipe what it does not know',
    () async {
      await backup.importJson(plan(), byUser: true);
      await plans.setEndDate('run-plan-2027', d('2027-03-31'));
      final old = jsonDecode(plan()) as Map;
      final row = ((old['tables'] as Map)['habits'] as List).first as Map;
      row['name'] = 'Renamed there';
      row['updated_at'] = clock.nowUtcMs() + 1000;
      await backup.importJson(jsonEncode(old));
      final h = (await habits.getHabit('h1'))!;
      expect((h.name, h.endDate), ('Renamed there', d('2027-03-31')));
    },
  );

  test('a full backup is never mistaken for a plan', () async {
    await habits.saveHabit(
      Habit(
        name: 'Mine',
        repeat: '{"kind":"daily"}',
        startDate: d('2026-12-01'),
      ),
    );
    final other = AppDatabase.memory();
    await BackupService(
      other,
      clock,
    ).importJson(await backup.exportJson(), byUser: true);
    expect(await PlanImports(other, clock).watch().first, isEmpty);
    await other.close();
  });

  test('skip and unskip, also for carried-over tasks', () async {
    final id = await tasks.saveTask(
      PlannerTask(title: 'Ride', date: d('2027-01-01')),
    );
    final today = d('2027-01-03');
    expect(await tasks.watchCarriedOver(today).first, hasLength(1));
    await tasks.setSkipped([id], true);
    expect(await tasks.watchCarriedOver(today).first, isEmpty);
    await tasks.setSkipped([id], false);
    expect(await tasks.watchCarriedOver(today).first, hasLength(1));
    await tasks.setSkipped([id], true);
    await tasks.setDone(id, true);
    final t = (await tasks.watchRange(today.addDays(-5), today).first).single;
    expect((t.done, t.skipped), (true, false));
  });

  test('numbers: one per day, cleared, synced to another device', () async {
    final repo = DriftMeasurementRepository(db, clock, _dev);
    final day = d('2027-01-04');
    await repo.put(Metric.weight.name, day, 70.4);
    clock.advance(const Duration(seconds: 1));
    await repo.put(Metric.weight.name, day, 70.1);
    await repo.put(Metric.sleep.name, day, null);
    expect((await repo.watchRange(day, day).first).single.value, 70.1);

    final other = AppDatabase.memory();
    final there = DriftMeasurementRepository(other, clock, 'x');
    await there.put(Metric.weight.name, day, 99);
    clock.advance(const Duration(seconds: 1));
    await repo.put(Metric.weight.name, day, 70);
    await BackupService(other, clock).importJson(await backup.exportJson());
    expect((await there.watchRange(day, day).first).single.value, 70);
    await other.close();

    await repo.put(Metric.weight.name, day, null);
    expect(await repo.watchRange(day, day).first, isEmpty);
    await repo.put(Metric.weight.name, day, 69);
    expect((await repo.watchRange(day, day).first).single.value, 69);
  });

  test('a version 2 database (2.0.x) upgrades with its data', () async {
    final dir = await Directory.systemTemp.createTemp('redline_v2_');
    final file = File('${dir.path}/a.sqlite');
    final first = AppDatabase(NativeDatabase(file));
    final h = DriftHabitRepository(first, clock, _dev);
    await h.saveHabit(
      Habit(
        name: 'Old',
        repeat: '{"kind":"daily"}',
        startDate: d('2026-12-01'),
      ),
    );
    await DriftPlannerRepository(
      first,
      clock,
      _dev,
    ).saveTask(PlannerTask(title: 'Old task', date: d('2026-12-02')));
    await first.close();
    // Take it back to what version 2 looked like.
    sql.sqlite3.open(file.path)
      ..execute('ALTER TABLE habits DROP COLUMN end_date')
      ..execute('ALTER TABLE tasks DROP COLUMN skipped')
      ..execute('DROP TABLE measurements')
      ..execute('PRAGMA user_version = 2')
      ..close();
    final up = AppDatabase(NativeDatabase(file));
    final hs = await DriftHabitRepository(up, clock, _dev).watchHabits().first;
    expect(hs.single.endDate, isNull);
    final p = DriftPlannerRepository(up, clock, _dev);
    final t = (await p.watchCarriedOver(d('2026-12-29')).first).single;
    expect(t.skipped, isFalse);
    await p.setSkipped([t.id!], true);
    await DriftMeasurementRepository(up, clock, _dev).put('sleep', t.date!, 7);
    await up.close();
    await dir.delete(recursive: true);
  });

  // Local only: REAL_PLAN=<folder with the plan's files> checks the parser
  // against the timer data in the plan's own web page.
  final real = Platform.environment['REAL_PLAN'];
  test('the real plan', skip: real == null, () async {
    final files = Directory(real!).listSync().whereType<File>();
    final json = files.firstWhere((f) => f.path.endsWith('Plan.json'));
    final html = files.firstWhere((f) => f.path.endsWith('.html'));
    await backup.importJson(await json.readAsString(), byUser: true);
    final p = (await plans.watch().first).single;
    expect((p.habits, p.tasks, p.targets), (11, 241, 5));
    final data =
        jsonDecode(
              RegExp(
                r'<script[^>]*id="data"[^>]*>(.*?)</script>',
                dotAll: true,
              ).firstMatch(await html.readAsString())!.group(1)!,
            )
            as Map;
    var rides = 0;
    for (final day in data['days'] as List) {
      final date = d(day['date'] as String);
      final list = await tasks.watchRange(date, date).first;
      final ride = [
        for (final t in list)
          if (t.title.startsWith('Ride')) t,
      ];
      for (final t in list) {
        if (!t.title.startsWith('Ride')) {
          expect(parseWorkout(t.note), isEmpty, reason: t.title);
        }
      }
      final seg = (day['seg'] ?? const []) as List;
      expect(ride.length, seg.isEmpty ? 0 : 1, reason: '$date');
      if (seg.isEmpty) continue;
      rides++;
      final got = parseWorkout(ride.single.note);
      expect(
        [for (final s in got) (s.seconds, s.zone, s.cue)],
        [for (final s in seg) (s[0], s[1], s[2])],
        reason: '$date',
      );
      expect(
        [for (final s in got) s.rpm.isEmpty ? '-' : s.rpm],
        [for (final s in seg) s[3]],
        reason: '$date',
      );
    }
    expect(rides, 64);
    await plans.remove(p.key);
    for (final t in ['habits', 'tasks', 'exam_targets']) {
      expect(await live(t), 0);
    }
  });
}
