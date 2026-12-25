import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:redline_daily/data/backup.dart';
import 'package:redline_daily/data/db/database.dart';
import 'package:redline_daily/data/drift_repositories.dart';
import 'package:redline_daily/data/models.dart';
import 'package:redline_daily/data/sync.dart';
import 'package:redline_daily/domain/dates.dart';

void main() {
  group('incomingWins (last write wins + tombstones)', () {
    const v = RecordVersion.new;
    test('missing local always takes incoming', () {
      expect(incomingWins(null, const RecordVersion(updatedAt: 1)), isTrue);
    });
    test('newer update wins, older or equal loses', () {
      expect(incomingWins(v(updatedAt: 10), v(updatedAt: 11)), isTrue);
      expect(incomingWins(v(updatedAt: 10), v(updatedAt: 10)), isFalse);
      expect(incomingWins(v(updatedAt: 10), v(updatedAt: 9)), isFalse);
    });
    test('tombstone beats an update that is not newer than the delete', () {
      expect(
        incomingWins(v(updatedAt: 10), v(updatedAt: 10, deletedAt: 10)),
        isTrue,
      );
      expect(
        incomingWins(v(updatedAt: 12), v(updatedAt: 11, deletedAt: 11)),
        isFalse,
      );
    });
    test('an edit newer than a local tombstone resurrects the record', () {
      expect(
        incomingWins(v(updatedAt: 10, deletedAt: 10), v(updatedAt: 11)),
        isTrue,
      );
      expect(
        incomingWins(v(updatedAt: 10, deletedAt: 10), v(updatedAt: 10)),
        isFalse,
      );
    });
  });

  group('BackupService', () {
    late AppDatabase a, b;
    late FakeClock clock;
    LocalDate d(String s) => LocalDate.parse(s);

    setUp(() {
      a = AppDatabase.memory();
      b = AppDatabase.memory();
      clock = FakeClock(DateTime.utc(2026, 12, 6, 10));
    });
    tearDown(() async {
      await a.close();
      await b.close();
    });

    Future<String> seed() async {
      final habits = DriftHabitRepository(a, clock, 'dev-a');
      final id = await habits.saveHabit(
        Habit(name: 'Water', repeat: '{}', startDate: d('2026-12-01')),
      );
      await habits.setEntry(id, d('2026-12-06'), value: 3, completed: false);
      final gone = await habits.saveHabit(
        Habit(name: 'Gone', repeat: '{}', startDate: d('2026-12-01')),
      );
      await habits.deleteHabit(gone);
      await DriftAttendanceRepository(
        a,
        clock,
        'dev-a',
      ).setStatus(d('2026-12-06'), AttendanceStatus.present);
      final settings = DriftSettingsRepository(a, clock);
      await settings.set('display.theme', 'light');
      await settings.deviceId();
      return id;
    }

    test('export includes tombstones but never local-only settings', () async {
      await seed();
      final m = jsonDecode(await BackupService(a, clock).exportJson()) as Map;
      expect(m['format'], 'redline-daily');
      expect(m['schemaVersion'], 2);
      final tables = m['tables'] as Map;
      expect((tables['habits'] as List), hasLength(2));
      expect(
        (tables['habits'] as List).where((r) => r['deleted_at'] != null),
        hasLength(1),
      );
      final keys = (tables['settings'] as List).map((r) => r['id']);
      expect(keys, ['display.theme']);
    });

    test('round trip into an empty database copies everything', () async {
      await seed();
      final json = await BackupService(a, clock).exportJson();
      final r = await BackupService(b, clock).importJson(json);
      expect(r.inserted, 5); // 2 habits, 1 entry, 1 attendance, 1 setting
      final again = await BackupService(b, clock).exportMap();
      final orig = await BackupService(a, clock).exportMap();
      expect(again['tables'], orig['tables']);
      // Re-importing the same file changes nothing.
      final r2 = await BackupService(b, clock).importJson(json);
      expect(r2.inserted + r2.updated, 0);
    });

    test('import never overwrites newer local edits', () async {
      final id = await seed();
      final json = await BackupService(a, clock).exportJson();
      await BackupService(b, clock).importJson(json);
      clock.advance(const Duration(hours: 1));
      await DriftHabitRepository(b, clock, 'dev-b').saveHabit(
        Habit(
          id: id,
          name: 'Water NEW',
          repeat: '{}',
          startDate: d('2026-12-01'),
        ),
      );
      await BackupService(b, clock).importJson(json); // old backup
      final h = await DriftHabitRepository(b, clock, 'dev-b').getHabit(id);
      expect(h!.name, 'Water NEW');
    });

    test('natural key merge: same day entry from another device', () async {
      final id = await seed();
      // Device B has its own entry row (different id) for the same day,
      // written earlier than A's.
      final full = await BackupService(a, clock).exportMap();
      final habitsOnly = {
        ...full,
        'tables': {'habits': (full['tables'] as Map)['habits']},
      };
      await BackupService(b, clock).importJson(jsonEncode(habitsOnly));
      final early = FakeClock(DateTime.utc(2026, 12, 6, 9));
      await DriftHabitRepository(
        b,
        early,
        'dev-b',
      ).setEntry(id, d('2026-12-06'), value: 1, completed: false);
      await BackupService(
        b,
        clock,
      ).importJson(await BackupService(a, clock).exportJson());
      final rows = await b.select(b.habitEntries).get();
      expect(rows, hasLength(1));
      expect(rows.single.value, 3); // A's newer write won
    });

    test('rejects foreign and newer-version files', () async {
      final s = BackupService(b, clock);
      expect(() => s.importJson('nope'), throwsA(isA<BackupFormatException>()));
      expect(
        () => s.importJson('{"format":"other"}'),
        throwsA(isA<BackupFormatException>()),
      );
      expect(
        () => s.importJson(
          '{"format":"redline-daily","schemaVersion":99,"tables":{}}',
        ),
        throwsA(isA<BackupFormatException>()),
      );
    });
  });
}
