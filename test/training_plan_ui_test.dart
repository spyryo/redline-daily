import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:redline_daily/app/app_shell.dart';
import 'package:redline_daily/app/settings.dart';
import 'package:redline_daily/data/backup.dart';
import 'package:redline_daily/data/db/database.dart';
import 'package:redline_daily/data/drift_repositories.dart';
import 'package:redline_daily/data/models.dart';
import 'package:redline_daily/data/providers.dart';
import 'package:redline_daily/domain/dates.dart';
import 'package:redline_daily/domain/metrics.dart';
import 'package:redline_daily/features/settings/plans_panel.dart';
import 'package:redline_daily/features/settings/settings_screen.dart';
import 'package:redline_daily/features/workout/workout_controller.dart';
import 'package:redline_daily/l10n/strings.dart';
import 'package:redline_daily/main.dart';
import 'package:redline_daily/theme/crt_settings.dart';
import 'package:redline_daily/widgets/hud_controls.dart';

LocalDate d(String s) => LocalDate.parse(s);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('redline/native'),
        (_) async => null,
      );
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late FakeClock clock;

  Future<void> settle(WidgetTester t, [int n = 6]) async {
    for (var i = 0; i < n; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f.last);
    await t.pump(const Duration(milliseconds: 100));
    await t.tap(f.last);
    await settle(t);
  }

  Future<DataLayer> boot(
    WidgetTester t,
    Future<void> Function(DataLayer) seed, {
    Size size = const Size(412, 900),
    String path = '/plan',
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final data = (await t.runAsync(
      () => DataLayer.open(AppDatabase.memory(), clock: clock),
    ))!;
    await t.runAsync(() => seed(data));
    addTearDown(() async {
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 6));
    });
    await t.pumpWidget(
      ProviderScope(
        overrides: data.overrides,
        child: RedlineApp(
          settings: AppSettings(crt: CrtIntensity.off)..theme = ThemePref.glass,
        ),
      ),
    );
    GoRouter.of(t.element(find.byType(AppShell))).go(path);
    await settle(t, 8);
    return data;
  }

  DriftPlannerRepository planner(DataLayer x) =>
      DriftPlannerRepository(x.db, x.clock, x.deviceId);
  Future<PlannerTask> only(WidgetTester t, DataLayer x) async =>
      (await t.runAsync(
        () => planner(x).watchRange(d('2027-01-01'), d('2027-12-31')).first,
      ))!.single;

  setUp(() => clock = FakeClock(DateTime.utc(2027, 1, 5, 6)));

  testWidgets('a note is readable line by line, and a task can be skipped', (
    t,
  ) async {
    final x = await boot(
      t,
      (x) => planner(x).saveTask(
        PlannerTask(
          title: 'Home Legs',
          note: 'Squat 3 x 12  //  Wall sit 3 x 30 s',
          date: d('2027-01-05'),
        ),
      ),
    );
    await tap(t, find.text('Home Legs'));
    expect(find.text('Squat 3 x 12'), findsOneWidget);
    expect(find.text('Wall sit 3 x 30 s'), findsOneWidget);
    expect(find.text('START WORKOUT'), findsNothing);
    await tap(t, find.text('SKIP'));
    expect((await only(t, x)).skipped, isTrue);
    expect(find.text('SKIPPED'), findsWidgets);
    await tap(t, find.text('UNDO'));
    expect((await only(t, x)).skipped, isFalse);
  });

  testWidgets('carried-over tasks go with one tap', (t) async {
    await boot(t, (x) async {
      for (final n in ['Old one', 'Old two']) {
        await planner(x).saveTask(PlannerTask(title: n, date: d('2027-01-02')));
      }
    });
    expect(find.text('Old one'), findsOneWidget);
    await tap(t, find.text('SKIP ALL'));
    expect(find.text('Old one'), findsNothing);
    expect(find.text('Old two'), findsNothing);
  });

  testWidgets('ride through a workout: steps, skip, finish, logged', (t) async {
    final x = await boot(
      t,
      (x) => planner(x).saveTask(
        PlannerTask(
          title: 'Ride 4 min',
          note:
              '1. 1 min Z1 (warm up, 80-90 rpm)  //  '
              '2. 1 x [ 1 min Z4 (hold on, 95 rpm) + 2 min off bike (stretch) ]',
          date: d('2027-01-05'),
        ),
      ),
    );
    await tap(t, find.text('Ride 4 min'));
    await tap(t, find.text('START WORKOUT'));
    expect(find.text('Z1 RECOVERY'), findsOneWidget);
    expect(find.text('80-90'), findsOneWidget);
    clock.advance(const Duration(seconds: 61));
    await settle(t, 2);
    expect(find.text('Z4 THRESHOLD'), findsOneWidget);
    expect(find.text('00:59'), findsOneWidget);
    // Back asks first, and does not lose the ride.
    await t.binding.handlePopRoute();
    await settle(t);
    await tap(t, find.text('KEEP GOING'));
    expect(find.text('Z4 THRESHOLD'), findsOneWidget);
    clock.advance(const Duration(seconds: 60));
    await settle(t, 2);
    expect(find.text('OFF THE BIKE'), findsOneWidget);
    await tap(t, find.bySemanticsLabel('NEXT STEP'));
    expect(find.text('HOW HARD WAS IT?'), findsOneWidget);
    await tap(t, find.text('7'));
    await tap(t, find.text('SAVE'));
    expect((await only(t, x)).done, isTrue);
    final day = d('2027-01-05');
    final rows = (await t.runAsync(
      () => DriftMeasurementRepository(
        x.db,
        x.clock,
        x.deviceId,
      ).watchRange(day, day).first,
    ))!;
    expect(
      {for (final m in rows) m.metric: m.value},
      {Metric.rideMinutes.name: 2.0, Metric.effort.name: 7.0},
    );
  });

  testWidgets('a workout survives closing the app', (t) async {
    final x = await boot(
      t,
      path: '/',
      (x) => DriftSettingsRepository(x.db, x.clock).set(
        'local.workout',
        '{"task":"t","title":"Long ride","done":0,"skipped":0,'
            '"since":${clock.nowUtcMs() - 30000},"steps":[[600,2,"steady",""]]}',
      ),
    );
    expect(find.text('Long ride'), findsOneWidget);
    await tap(t, find.text('RESUME'));
    expect(find.text('Z2 ENDURANCE'), findsOneWidget);
    expect(find.text('09:30'), findsOneWidget);
    final c = ProviderScope.containerOf(
      t.element(find.byType(AppShell, skipOffstage: false)),
    );
    c.read(workoutProvider.notifier).discard();
    await settle(t, 2);
    expect(x, isNotNull);
  });

  testWidgets('check-in: advice, limits, stored and shown', (t) async {
    await boot(t, path: '/', (_) async {});
    await tap(t, find.text('LOG'));
    final fields = find.byType(HudTextField);
    expect(fields, findsNWidgets(5));
    await t.enterText(find.byType(EditableText).at(0), '6');
    await t.enterText(find.byType(EditableText).at(1), '2');
    await t.enterText(find.byType(EditableText).at(3), '7');
    await settle(t, 1);
    expect(find.text('DO HALF THE HARD PART'), findsOneWidget);
    await tap(t, find.text('SAVE'));
    expect(find.textContaining('25 TO'), findsOneWidget, reason: '7 kg');
    await t.enterText(find.byType(EditableText).at(3), '70,4');
    await tap(t, find.text('SAVE'));
    expect(find.text('DO HALF THE HARD PART'), findsOneWidget);
    expect(find.text('SLEEP 6 H  SORENESS 2/5'), findsOneWidget);
    GoRouter.of(t.element(find.byType(AppShell))).go('/stats');
    await settle(t);
    await tap(t, find.text('BODY'));
    expect(find.text('70.4 KG'), findsOneWidget);
  });

  testWidgets('a habit past its last day is gone from today', (t) async {
    await boot(t, path: '/habits', (x) async {
      final repo = DriftHabitRepository(x.db, x.clock, x.deviceId);
      for (final (n, e) in [('Ended', '2027-01-04'), ('Going', '2027-01-05')]) {
        await repo.saveHabit(
          Habit(
            name: n,
            repeat: '{"kind":"daily"}',
            startDate: d('2027-01-01'),
            endDate: d(e),
          ),
        );
      }
    });
    expect(find.text('Going'), findsOneWidget);
    expect(find.text('Ended'), findsNothing);
    await tap(t, find.text('ALL'));
    expect(find.text('Ended'), findsOneWidget);
    expect(find.text('ENDED 2027-01-04'), findsOneWidget);
  });

  testWidgets('an imported plan: habits stop with it, and one tap removes it', (
    t,
  ) async {
    final x = await boot(t, path: '/settings', (x) async {
      final from = DataLayer.open(AppDatabase.memory(), clock: clock);
      final other = (await from).db;
      await DriftHabitRepository(other, clock, 'race-plan').saveHabit(
        Habit(
          name: 'Easy run',
          repeat: '{"kind":"daily"}',
          startDate: d('2027-01-01'),
        ),
      );
      await DriftPlannerRepository(
        other,
        clock,
        'race-plan',
      ).saveTask(PlannerTask(title: 'Race', date: d('2027-02-01')));
      final file = await BackupService(other, clock).exportMap();
      (file['tables'] as Map).remove('settings');
      await BackupService(
        x.db,
        x.clock,
      ).importJson(jsonEncode(file), byUser: true);
      await other.close();
    });
    await tap(
      t,
      find.descendant(
        of: find.byType(SettingsScreen),
        matching: find.text(S.settingsTabMore),
      ),
    );
    expect(find.text('RACE PLAN'), findsOneWidget);
    final section = t.element(find.byType(PlansSection));
    unawaited(offerPlanEnd(section, section as WidgetRef));
    await settle(t);
    await tap(t, find.text('STOP ON 2027-02-01'));
    expect(find.textContaining('UNTIL 2027-02-01'), findsOneWidget);
    await settle(t, 20); // let the toast go
    await tap(t, find.text('REMOVE PLAN'));
    await tap(t, find.text('REMOVE PLAN'));
    expect(find.text('RACE PLAN'), findsNothing);
    final left = await t.runAsync(
      () => DriftHabitRepository(x.db, x.clock, 'x').watchHabits().first,
    );
    expect(left, isEmpty);
    await tap(t, find.text('UNDO'));
    expect(find.text('RACE PLAN'), findsOneWidget);
  });

  // Local only: pictures of the new screens with the real plan loaded.
  final real = Platform.environment['REAL_PLAN'];
  final shots = Platform.environment['SNAPSHOTS'] == '1' && real != null;
  for (final (size, tag) in [
    (const Size(412, 900), 'phone'),
    (const Size(360, 640), 'small'),
    (const Size(1440, 900), 'desk'),
  ]) {
    for (final shot in [
      'dash',
      'plan',
      'task',
      'ride',
      'ridden',
      'checkin',
      'body',
      'data',
      'habit',
      'editor',
      'week',
    ]) {
      testWidgets('shot $tag $shot', skip: !shots, (t) async {
        await t.runAsync(() async {
          final l = FontLoader('VCR')
            ..addFont(rootBundle.load('assets/fonts/VCR_OSD_MONO_1.001.ttf'));
          await l.load();
        });
        final x = await boot(
          t,
          size: size,
          path: switch (shot) {
            'dash' || 'checkin' => '/',
            'body' => '/stats',
            'data' => '/settings',
            'habit' || 'editor' => '/habits',
            _ => '/plan',
          },
          (x) async {
            final f = Directory(real!).listSync().whereType<File>().firstWhere(
              (f) => f.path.endsWith('Plan.json'),
            );
            await BackupService(
              x.db,
              x.clock,
            ).importJson(await f.readAsString(), byUser: true);
            final m = DriftMeasurementRepository(x.db, x.clock, x.deviceId);
            for (var i = 0; i < 20; i++) {
              final day = d('2027-01-05').addDays(-i);
              await m.put('weight', day, 70 + i * 0.12 + (i % 3) * 0.2);
              await m.put('sleep', day, 6.5 + (i % 4) * 0.5);
              await m.put('soreness', day, 1.0 + i % 3);
            }
            await m.put('thresholdHr', d('2027-01-01'), 173);
          },
        );
        for (var i = 0; i < 3; i++) {
          await t.runAsync(() async {
            for (final e in find.byType(Image).evaluate()) {
              await precacheImage((e.widget as Image).image, e);
            }
          });
          await settle(t, 2);
        }
        final ride = find.textContaining('Ride ');
        switch (shot) {
          case 'task':
            await tap(t, ride);
          case 'ride' || 'ridden':
            await tap(t, ride);
            await tap(t, find.text('START WORKOUT'));
            clock.advance(
              shot == 'ride'
                  ? const Duration(minutes: 9)
                  : const Duration(hours: 1),
            );
            await settle(t, 3);
          case 'checkin':
            await tap(t, find.text('EDIT'));
          case 'body':
            await tap(t, find.text('BODY'));
          case 'data':
            await tap(
              t,
              find.descendant(
                of: find.byType(SettingsScreen),
                matching: find.text(S.settingsTabMore),
              ),
            );
            await t.ensureVisible(find.text('REMOVE PLAN'));
            await settle(t, 1);
          case 'habit':
            await tap(t, find.textContaining('Food plan'));
          case 'editor':
            await tap(t, find.textContaining('Food plan'));
            await tap(t, find.text('EDIT'));
            await t.ensureVisible(find.text('LAST DAY'));
            await settle(t, 1);
          case 'week':
            await tap(t, find.text('WEEK'));
        }
        expect(x, isNotNull);
        final dir = Directory('build/plan_snapshots')
          ..createSync(recursive: true);
        await expectLater(
          find.byType(RedlineApp),
          matchesGoldenFile('../${dir.path}/${tag}_$shot.png'),
        );
      });
    }
  }
}
