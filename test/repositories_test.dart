import 'package:flutter_test/flutter_test.dart';
import 'package:redline_daily/data/db/database.dart';
import 'package:redline_daily/data/drift_repositories.dart';
import 'package:redline_daily/data/models.dart';
import 'package:redline_daily/domain/dates.dart';

void main() {
  late AppDatabase db;
  late FakeClock clock;
  const dev = 'device-a';
  LocalDate d(String s) => LocalDate.parse(s);

  setUp(() {
    db = AppDatabase.memory();
    clock = FakeClock(DateTime.utc(2026, 12, 6, 10));
  });
  tearDown(() => db.close());

  group('HabitRepository', () {
    test('several reminder times survive a round trip', () async {
      final repo = DriftHabitRepository(db, clock, dev);
      final id = await repo.saveHabit(
        Habit(
          name: 'Water',
          repeat: '{"kind":"daily"}',
          startDate: d('2026-12-01'),
          reminderMinute: 420,
          extraReminders: const [1170, 720],
        ),
      );
      final h = await repo.getHabit(id);
      expect(h!.reminderMinutes, [420, 720, 1170]);
    });

    test(
      'save stamps uuid, timestamps and device; update keeps createdAt',
      () async {
        final repo = DriftHabitRepository(db, clock, dev);
        final id = await repo.saveHabit(
          Habit(
            name: 'Water',
            repeat: '{"kind":"daily"}',
            startDate: d('2026-12-01'),
            goalType: GoalType.count,
            goalTarget: 5,
          ),
        );
        expect(
          id,
          matches(
            RegExp(
              r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
            ),
          ),
        );
        final row1 = await db.select(db.habits).getSingle();
        clock.advance(const Duration(minutes: 5));
        await repo.saveHabit(
          (await repo.getHabit(id))!.copyWith(name: 'Water!'),
        );
        final row2 = await db.select(db.habits).getSingle();
        expect(row2.createdAt, row1.createdAt);
        expect(row2.updatedAt, greaterThan(row1.updatedAt));
        expect(row2.deviceId, dev);
        expect(row2.name, 'Water!');
      },
    );

    test('archive filters; delete tombstones habit and entries', () async {
      final repo = DriftHabitRepository(db, clock, dev);
      final id = await repo.saveHabit(
        Habit(name: 'Gym', repeat: '{}', startDate: d('2026-12-01')),
      );
      await repo.setEntry(id, d('2026-12-05'), value: 1, completed: true);
      expect(await repo.watchHabits().first, hasLength(1));
      await repo.setArchived(id, true);
      expect(await repo.watchHabits().first, isEmpty);
      expect(await repo.watchHabits(archived: true).first, hasLength(1));
      await repo.deleteHabit(id);
      expect(await repo.watchHabits(archived: true).first, isEmpty);
      expect(await repo.getHabit(id), isNull);
      // Tombstones stay in the table (never hard-deleted).
      expect((await db.select(db.habits).getSingle()).deletedAt, isNotNull);
      expect(
        (await db.select(db.habitEntries).getSingle()).deletedAt,
        isNotNull,
      );
      expect(
        await repo.entriesFor(id, d('2026-12-01'), d('2026-12-31')),
        isEmpty,
      );
    });

    test(
      'one entry per habit per day; clear then set revives the row',
      () async {
        final repo = DriftHabitRepository(db, clock, dev);
        final id = await repo.saveHabit(
          Habit(name: 'Read', repeat: '{}', startDate: d('2026-12-01')),
        );
        await repo.setEntry(id, d('2026-12-06'), value: 1, completed: false);
        await repo.setEntry(id, d('2026-12-06'), value: 3, completed: true);
        var rows = await db.select(db.habitEntries).get();
        expect(rows, hasLength(1));
        final entryId = rows.single.id;
        await repo.clearEntry(id, d('2026-12-06'));
        expect(
          await repo.watchEntries(d('2026-12-06'), d('2026-12-06')).first,
          isEmpty,
        );
        await repo.setEntry(id, d('2026-12-06'), value: 2, completed: false);
        rows = await db.select(db.habitEntries).get();
        expect(rows.single.id, entryId);
        expect(rows.single.deletedAt, isNull);
        expect(rows.single.value, 2);
      },
    );

    test('entry range is inclusive and bucketed by local date', () async {
      final repo = DriftHabitRepository(db, clock, dev);
      final id = await repo.saveHabit(
        Habit(name: 'X', repeat: '{}', startDate: d('2026-11-01')),
      );
      for (final k in [
        '2026-11-30',
        '2026-12-01',
        '2026-12-31',
        '2027-01-01',
      ]) {
        await repo.setEntry(id, d(k), value: 1, completed: true);
      }
      final dec = await repo.entriesFor(id, d('2026-12-01'), d('2026-12-31'));
      expect(dec.map((e) => e.date.key), ['2026-12-01', '2026-12-31']);
    });

    test('a time-zone change does not move stored entries', () async {
      // Logged at 22:30 UTC by a user in India (local 04:00 next day).
      final india = FakeClock(
        DateTime.utc(2026, 12, 6, 22, 30),
        offset: const Duration(hours: 5, minutes: 30),
      );
      final repo = DriftHabitRepository(db, india, dev);
      final id = await repo.saveHabit(
        Habit(name: 'Run', repeat: '{}', startDate: d('2026-12-01')),
      );
      await repo.setEntry(id, india.today(), value: 1, completed: true);
      // User flies to US Pacific; the same instant is now Dec 6 locally.
      india.offset = const Duration(hours: -8);
      final e = await repo.entriesFor(id, d('2026-12-07'), d('2026-12-07'));
      expect(e.single.date.key, '2026-12-07');
    });
  });

  group('PlannerRepository', () {
    test('carried over = unfinished tasks before the day', () async {
      final repo = DriftPlannerRepository(db, clock, dev);
      final a = await repo.saveTask(
        PlannerTask(title: 'old', date: d('2026-12-05')),
      );
      await repo.saveTask(
        PlannerTask(title: 'done old', date: d('2026-12-04'), done: true),
      );
      await repo.saveTask(PlannerTask(title: 'today', date: d('2026-12-06')));
      await repo.saveTask(const PlannerTask(title: 'inbox'));
      final carried = await repo.watchCarriedOver(d('2026-12-06')).first;
      expect(carried.map((t) => t.title), ['old']);
      await repo.setDone(a, true);
      expect(await repo.watchCarriedOver(d('2026-12-06')).first, isEmpty);
      final day = await repo.watchRange(d('2026-12-06'), d('2026-12-06')).first;
      expect(day.single.title, 'today');
    });

    test('setDone stamps doneAt; delete hides', () async {
      final repo = DriftPlannerRepository(db, clock, dev);
      final id = await repo.saveTask(
        PlannerTask(title: 't', date: d('2026-12-06')),
      );
      await repo.setDone(id, true);
      expect(
        (await db.select(db.tasks).getSingle()).doneAtUtc,
        clock.nowUtcMs(),
      );
      await repo.deleteTask(id);
      expect(
        await repo.watchRange(d('2026-12-01'), d('2026-12-31')).first,
        isEmpty,
      );
    });
  });

  group('AttendanceRepository', () {
    test('one status per day, overwrite and clear', () async {
      final repo = DriftAttendanceRepository(db, clock, dev);
      await repo.setStatus(d('2026-12-01'), AttendanceStatus.present);
      await repo.setStatus(d('2026-12-01'), AttendanceStatus.absent);
      await repo.setStatus(d('2026-12-02'), AttendanceStatus.holiday);
      final all = await repo.all();
      expect(all.map((a) => '${a.date}:${a.status.name}'), [
        '2026-12-01:absent',
        '2026-12-02:holiday',
      ]);
      await repo.clear(d('2026-12-01'));
      expect((await repo.all()).single.date.key, '2026-12-02');
    });
  });

  group('StudyRepository', () {
    test('subjects, sessions by day, targets', () async {
      final repo = DriftStudyRepository(db, clock, dev);
      final maths = await repo.saveSubject(const Subject(name: 'MATHS'));
      await repo.saveSession(
        StudySession(
          subjectId: maths,
          mode: StudyMode.pomodoro,
          startUtc: 1,
          endUtc: 2,
          accumulatedMs: 25 * 60000,
          date: d('2026-12-06'),
        ),
      );
      final s = await repo
          .watchSessions(d('2026-12-06'), d('2026-12-06'))
          .first;
      expect(s.single.accumulatedMs, 25 * 60000);
      final tid = await repo.saveTarget(
        const ExamTarget(name: 'FINALS', targetUtc: 1800000000000),
      );
      await repo.deleteTarget(tid);
      expect(await repo.watchTargets().first, isEmpty);
      await repo.deleteSubject(maths);
      expect(await repo.watchSubjects().first, isEmpty);
    });
  });

  group('SettingsRepository', () {
    test('device id is created once and persists', () async {
      final a = await DriftSettingsRepository(db, clock).deviceId();
      final b = await DriftSettingsRepository(db, clock).deviceId();
      expect(a, b);
    });

    test('get / set / watch', () async {
      final repo = DriftSettingsRepository(db, clock);
      expect(await repo.get('display.theme'), isNull);
      await repo.set('display.theme', 'light');
      expect(await repo.get('display.theme'), 'light');
      expect(await repo.watch('display.theme').first, 'light');
    });
  });

  test('schema version and migration strategy create all tables', () async {
    expect(db.schemaVersion, 2);
    final names =
        (await db
                .customSelect(
                  "SELECT name FROM sqlite_master WHERE type='table'",
                )
                .get())
            .map((r) => r.read<String>('name'))
            .toSet();
    for (final t in kSyncedTables) {
      expect(names, contains(t));
    }
  });

  test('wipeUserData deletes data but keeps settings', () async {
    final habits = DriftHabitRepository(db, clock, dev);
    final id = await habits.saveHabit(
      Habit(name: 'x', repeat: '{"kind":"daily"}', startDate: d('2026-12-01')),
    );
    await habits.setEntry(id, d('2026-12-02'), value: 1, completed: true);
    await db
        .into(db.settings)
        .insertOnConflictUpdate(
          SettingsCompanion.insert(
            id: 'k',
            value: 'v',
            createdAt: 1,
            updatedAt: 1,
            deviceId: dev,
          ),
        );
    await db.wipeUserData();
    expect(await db.select(db.habits).get(), isEmpty);
    expect(await db.select(db.habitEntries).get(), isEmpty);
    expect(await db.select(db.settings).get(), hasLength(1));
  });
}
