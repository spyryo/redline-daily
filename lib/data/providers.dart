import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../domain/dates.dart';
import 'backup.dart';
import 'db/database.dart';
import 'drift_repositories.dart';
import 'plan_imports.dart';
import 'repositories.dart';
import 'storage_optimizer.dart';
import 'sync.dart';

/// Everything the data layer needs, created once at startup by
/// [DataLayer.open] and injected through [DataLayer.overrides].
class DataLayer {
  DataLayer._(this.db, this.clock, this.deviceId, this.settings);

  final AppDatabase db;
  final Clock clock;
  final String deviceId;
  final DriftSettingsRepository settings;

  static Future<DataLayer> open(
    AppDatabase db, {
    Clock clock = const SystemClock(),
  }) async {
    final settings = DriftSettingsRepository(db, clock);
    final id = await settings.deviceId();
    return DataLayer._(db, clock, id, settings);
  }

  List<Override> get overrides => [
    databaseProvider.overrideWithValue(db),
    clockProvider.overrideWithValue(clock),
    deviceIdProvider.overrideWithValue(deviceId),
    settingsRepositoryProvider.overrideWithValue(settings),
  ];
}

T _missing<T>() => throw StateError(
  'Data layer not initialised: wrap the app in a ProviderScope with '
  'DataLayer.overrides.',
);

final databaseProvider = Provider<AppDatabase>((ref) => _missing());
final clockProvider = Provider<Clock>((ref) => const SystemClock());
final deviceIdProvider = Provider<String>((ref) => _missing());
final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => _missing(),
);

final habitRepositoryProvider = Provider<HabitRepository>(
  (ref) => DriftHabitRepository(
    ref.watch(databaseProvider),
    ref.watch(clockProvider),
    ref.watch(deviceIdProvider),
  ),
);

final plannerRepositoryProvider = Provider<PlannerRepository>(
  (ref) => DriftPlannerRepository(
    ref.watch(databaseProvider),
    ref.watch(clockProvider),
    ref.watch(deviceIdProvider),
  ),
);

final attendanceRepositoryProvider = Provider<AttendanceRepository>(
  (ref) => DriftAttendanceRepository(
    ref.watch(databaseProvider),
    ref.watch(clockProvider),
    ref.watch(deviceIdProvider),
  ),
);

final studyRepositoryProvider = Provider<StudyRepository>(
  (ref) => DriftStudyRepository(
    ref.watch(databaseProvider),
    ref.watch(clockProvider),
    ref.watch(deviceIdProvider),
  ),
);

final rankRepositoryProvider = Provider<RankRepository>(
  (ref) => DriftRankRepository(
    ref.watch(databaseProvider),
    ref.watch(clockProvider),
    ref.watch(deviceIdProvider),
  ),
);

final measurementRepositoryProvider = Provider<MeasurementRepository>(
  (ref) => DriftMeasurementRepository(
    ref.watch(databaseProvider),
    ref.watch(clockProvider),
    ref.watch(deviceIdProvider),
  ),
);

final planImportsProvider = Provider<PlanImports>(
  (ref) => PlanImports(ref.watch(databaseProvider), ref.watch(clockProvider)),
);

final syncServiceProvider = Provider<SyncService>(
  (ref) => const NoopSyncService(),
);

final syncStatusProvider = StreamProvider<SyncStatus>(
  (ref) => ref.watch(syncServiceProvider).watchStatus(),
);

final storageOptimizerProvider = Provider<StorageOptimizer>(
  (ref) => StorageOptimizer(
    ref.watch(databaseProvider),
    ref.watch(clockProvider),
    ref.watch(settingsRepositoryProvider),
  ),
);

final backupServiceProvider = Provider<BackupService>(
  (ref) => BackupService(ref.watch(databaseProvider), ref.watch(clockProvider)),
);
