import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:redline_daily/data/backup.dart';
import 'package:redline_daily/data/db/database.dart';
import 'package:redline_daily/data/drift_repositories.dart';
import 'package:redline_daily/data/google_auth.dart';
import 'package:redline_daily/data/google_drive_sync.dart';
import 'package:redline_daily/data/models.dart';
import 'package:redline_daily/data/storage_optimizer.dart';
import 'package:redline_daily/data/sync.dart';
import 'package:redline_daily/domain/dates.dart';

class _FakeAuth implements GoogleAuthClient {
  _FakeAuth({this.email = 'tester@gmail.com', this.name = 'Test User'});
  final String email, name;
  bool revoked = false;

  @override
  Future<GoogleAuthResult> signIn({
    required String clientId,
    String clientSecret = '',
    bool silent = false,
  }) async => GoogleAuthResult(
    accessToken: 'fake-access-token',
    expiresAtUtcMs: DateTime.utc(2099).millisecondsSinceEpoch,
    email: email,
    displayName: name,
    refreshToken: 'fake-refresh-token',
  );

  @override
  Future<({String accessToken, int expiresAtUtcMs})?> refresh({
    required String clientId,
    required String clientSecret,
    required String refreshToken,
  }) async => (
    accessToken: 'refreshed-access-token',
    expiresAtUtcMs: DateTime.utc(2099).millisecondsSinceEpoch,
  );

  @override
  Future<void> revoke(String accessToken) async {
    revoked = true;
  }
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('StorageOptimizer', () {
    test('offline compact purges all tombstones and old rank snapshots', () async {
      final clock = FakeClock(DateTime.utc(2026, 12, 14, 12));
      final db = AppDatabase.memory();
      addTearDown(db.close);
      final settings = DriftSettingsRepository(db, clock);
      final habits = DriftHabitRepository(db, clock, 'dev-a');
      final ranks = DriftRankRepository(db, clock, 'dev-a');
      final opt = StorageOptimizer(db, clock, settings);

      final keepId = await habits.saveHabit(
        Habit(
          name: 'Keep',
          repeat: '{"kind":"daily"}',
          startDate: const LocalDate(2026, 12, 1),
        ),
      );
      final delId = await habits.saveHabit(
        Habit(
          name: 'Deleted',
          repeat: '{"kind":"daily"}',
          startDate: const LocalDate(2026, 12, 1),
        ),
      );
      await habits.deleteHabit(delId);

      // One old snapshot (>365 days) and one recent snapshot.
      await ranks.putSnapshot(
        const RankSnapshot(
          date: LocalDate(2024, 1, 1),
          score: 50,
          rank: 'B',
        ),
      );
      await ranks.putSnapshot(
        const RankSnapshot(
          date: LocalDate(2026, 12, 14),
          score: 82,
          rank: 'S',
        ),
      );

      final before = await opt.inspect();
      expect(before.activeRecords, 3); // 1 habit + 2 snapshots
      expect(before.tombstoneRecords, 1);

      final res = await opt.compact(offlineOnly: true);
      expect(res.tombstonesRemoved, 1);
      expect(res.oldSnapshotsRemoved, 1);

      final after = await opt.inspect();
      expect(after.tombstoneRecords, 0);
      expect(after.activeRecords, 2); // 1 habit + 1 recent snapshot
      expect((await habits.getHabit(keepId))?.name, 'Keep');
    });

    test('sync-mode compact keeps recent tombstones (<30d) for propagation', () async {
      final clock = FakeClock(DateTime.utc(2026, 12, 14, 12));
      final db = AppDatabase.memory();
      addTearDown(db.close);
      final settings = DriftSettingsRepository(db, clock);
      final habits = DriftHabitRepository(db, clock, 'dev-a');
      final opt = StorageOptimizer(db, clock, settings);

      final id = await habits.saveHabit(
        Habit(
          name: 'Recent Delete',
          repeat: '{"kind":"daily"}',
          startDate: const LocalDate(2026, 12, 1),
        ),
      );
      await habits.deleteHabit(id);

      final res = await opt.compact(offlineOnly: false, keepTombstoneDays: 30);
      expect(res.tombstonesRemoved, 0);
      expect((await opt.inspect()).tombstoneRecords, 1);
    });
  });

  group('GoogleDriveSyncService', () {
    test('signs in with Gmail, merges remote Drive data, uploads, and signs out', () async {
      final utc = DateTime.utc(2026, 12, 14, 12);
      final now = utc.millisecondsSinceEpoch;
      final clock = FakeClock(utc);

      // Prepare a remote backup JSON coming from another device ("phone").
      final remoteDb = AppDatabase.memory();
      addTearDown(remoteDb.close);
      final remoteHabits = DriftHabitRepository(remoteDb, clock, 'phone-1');
      await remoteHabits.saveHabit(
        Habit(
          name: 'Phone Habit',
          repeat: '{"kind":"daily"}',
          startDate: const LocalDate(2026, 12, 10),
        ),
      );
      String? drivePayload = await BackupService(remoteDb, clock).exportCompactJson();
      String? driveFileId = 'drive-file-123';

      // Local device ("desktop") has its own habit.
      final localDb = AppDatabase.memory();
      addTearDown(localDb.close);
      final localSettings = DriftSettingsRepository(localDb, clock);
      final localHabits = DriftHabitRepository(localDb, clock, 'desktop-1');
      await localHabits.saveHabit(
        Habit(
          name: 'Desktop Habit',
          repeat: '{"kind":"daily"}',
          startDate: const LocalDate(2026, 12, 12),
        ),
      );

      final auth = _FakeAuth();
      final mockHttp = MockClient((req) async {
        if (req.url.path == '/drive/v3/files' && req.method == 'GET') {
          return http.Response(
            jsonEncode({
              'files': driveFileId == null ? [] : [{'id': driveFileId}],
            }),
            200,
          );
        }
        if (req.url.path == '/drive/v3/files/$driveFileId' &&
            req.method == 'GET') {
          return http.Response(drivePayload ?? '', 200);
        }
        if (req.url.path == '/upload/drive/v3/files/$driveFileId' &&
            req.method == 'PATCH') {
          drivePayload = utf8.decode(req.bodyBytes);
          return http.Response(jsonEncode({'id': driveFileId}), 200);
        }
        return http.Response('unexpected ${req.method} ${req.url}', 404);
      });

      final sync = GoogleDriveSyncService(
        backup: BackupService(localDb, clock),
        settings: localSettings,
        optimizer: StorageOptimizer(localDb, clock, localSettings),
        clock: clock,
        auth: auth,
        httpClient: mockHttp,
      );
      addTearDown(sync.dispose);

      await sync.init();
      expect(sync.state, SyncState.localOnly);

      await sync.configureClient(clientId: 'test-client.apps.googleusercontent.com');
      await sync.signInWithGoogle();

      expect(sync.state, SyncState.idle);
      expect(sync.status.email, 'tester@gmail.com');
      expect(sync.status.lastSyncUtc, now);
      expect(sync.status.remoteBytes, greaterThan(0));

      // Both desktop and phone habits now exist locally AND in uploaded Drive payload!
      final merged = await localHabits.watchHabits().first;
      expect(merged.map((h) => h.name), containsAll(['Desktop Habit', 'Phone Habit']));
      expect(drivePayload, contains('Desktop Habit'));
      expect(drivePayload, contains('Phone Habit'));

      // Sign out returns to offline mode and revokes token.
      await sync.signOut();
      expect(sync.state, SyncState.localOnly);
      expect(sync.status.signedIn, isFalse);
      expect(auth.revoked, isTrue);
    });
  });
}
