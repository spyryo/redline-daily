import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:redline_daily/app/settings.dart';
import 'package:redline_daily/data/backup.dart';
import 'package:redline_daily/data/db/database.dart';
import 'package:redline_daily/data/db/db_backup.dart';
import 'package:redline_daily/data/drift_repositories.dart';
import 'package:redline_daily/data/models.dart';
import 'package:redline_daily/data/plan_imports.dart';
import 'package:redline_daily/domain/dates.dart';

/// `fixtures/v1_0_0.sqlite` was written by the released v1.0.0 code: two
/// habits with 12 ticked days, five focus sessions, five attendance days,
/// a task, a rank snapshot, a changed setting and no theme ever chosen.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late Directory dir;
  late File file;
  final clock = FakeClock(DateTime.utc(2026, 12, 24, 10));
  const lo = LocalDate(2026, 1, 1), hi = LocalDate(2026, 12, 31);

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('redline_upgrade_');
    file = await File(
      'test/fixtures/v1_0_0.sqlite',
    ).copy(p.join(dir.path, 'redline_daily.sqlite'));
  });
  tearDown(() => dir.delete(recursive: true));

  Future<void> expectEverything(AppDatabase db) async {
    final habits = DriftHabitRepository(db, clock, 'v2');
    final list = await habits.watchHabits().first;
    expect({for (final h in list) h.name}, {'Gym', 'Read 20 pages'});
    for (final h in list) {
      final es = await habits.entriesFor(h.id!, lo, hi);
      expect(es.where((e) => e.completed), hasLength(12));
    }
    final study = DriftStudyRepository(db, clock, 'v2');
    final sessions = await study.watchSessions(lo, hi).first;
    expect(sessions, hasLength(5));
    expect(sessions.fold<int>(0, (a, s) => a + s.accumulatedMs), 5 * 1500000);
    expect((await study.watchSubjects().first).single.name, 'PHYSICS');
    final att = await DriftAttendanceRepository(db, clock, 'v2').all();
    expect(att, hasLength(5));
    expect(att.where((a) => a.status == AttendanceStatus.absent), hasLength(1));
    final tasks = await DriftPlannerRepository(
      db,
      clock,
      'v2',
    ).watchRange(lo, hi).first;
    expect(tasks.single.title, 'Lab report');
    final ranks = await DriftRankRepository(
      db,
      clock,
      'v2',
    ).watchSnapshots(lo, hi).first;
    expect(ranks.single.rank, 'A');
  }

  test('a v1.0.0 database opens in v2 with everything in it', () async {
    final db = AppDatabase(NativeDatabase(file));
    await expectEverything(db);
    final s = AppSettings();
    await s.attach(DriftSettingsRepository(db, clock));
    expect(s.weeklyStudyMin, 900, reason: 'changed settings are kept');
    expect(s.theme, ThemePref.glass, reason: 'azure when never chosen');
    await db.close();
  });

  // The fixture's rows say "v1"; the released app stamped them with this id.
  test('this device is never taken for an imported plan', () async {
    final db = AppDatabase(NativeDatabase(file));
    final id = await DriftSettingsRepository(db, clock).deviceId();
    expect(PlanImports.isPlanKey(id), isFalse);
    await db.close();
  });

  test('a theme chosen in v1 is kept', () async {
    final db = AppDatabase(NativeDatabase(file));
    final repo = DriftSettingsRepository(db, clock);
    await repo.set(AppSettings.kTheme, 'dark');
    final s = AppSettings();
    await s.attach(repo);
    expect(s.theme, ThemePref.dark);
    await db.close();
  });

  test('first launch of a new version copies the database once', () async {
    final copy = await backupBeforeUpgrade(file, 'v2.0.0');
    expect(copy, isNotNull);
    final db = AppDatabase(NativeDatabase(copy!));
    await expectEverything(db);
    await db.close();
    expect(await backupBeforeUpgrade(file, 'v2.0.0'), isNull);
  });

  test('the copy includes changes still in the write-ahead log', () async {
    final live = AppDatabase(
      NativeDatabase(file, setup: (d) => d.execute('PRAGMA journal_mode=WAL')),
    );
    await DriftHabitRepository(live, clock, 'v2').saveHabit(
      const Habit(name: 'Late one', repeat: '{"kind":"daily"}', startDate: lo),
    );
    final copy = await backupBeforeUpgrade(file, 'v2.0.0');
    final db = AppDatabase(NativeDatabase(copy!));
    final names = await DriftHabitRepository(
      db,
      clock,
      'v2',
    ).watchHabits().first;
    expect(names.map((h) => h.name), contains('Late one'));
    await db.close();
    await live.close();
  });

  test('only the newest three copies are kept; no database is fine', () async {
    for (var i = 1; i <= 5; i++) {
      await backupBeforeUpgrade(file, 'v2.0.$i', now: DateTime(2027, 1, i));
    }
    final left = Directory(p.join(dir.path, 'backups'))
        .listSync()
        .where((f) => f.path.endsWith('.sqlite'))
        .map((f) => p.basename(f.path))
        .toList();
    expect(left, hasLength(3));
    expect(left.any((n) => n.contains('v2.0.5')), isTrue);
    final none = File(p.join(dir.path, 'sub', 'none.sqlite'));
    expect(await backupBeforeUpgrade(none, 'v2.0.0'), isNull);
  });

  test(
    'a v1.0.0 export imports into an empty v2 (old phone app -> new)',
    () async {
      final old = AppDatabase(NativeDatabase(file));
      final json = await BackupService(old, clock).exportJson();
      await old.close();
      final fresh = AppDatabase.memory();
      await BackupService(fresh, clock).importJson(json);
      await expectEverything(fresh);
      await fresh.close();
    },
  );
}
