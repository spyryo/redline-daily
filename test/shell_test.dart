import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:redline_daily/data/db/database.dart';
import 'package:redline_daily/data/drift_repositories.dart';
import 'package:redline_daily/data/models.dart';
import 'package:redline_daily/data/providers.dart';
import 'package:redline_daily/domain/dates.dart';
import 'package:redline_daily/app/settings.dart';
import 'package:redline_daily/effects/frame_monitor.dart';
import 'package:go_router/go_router.dart';
import 'package:redline_daily/app/app_shell.dart';
import 'package:redline_daily/main.dart';
import 'package:redline_daily/theme/crt_settings.dart';
import 'package:redline_daily/theme/tokens.dart';
import 'package:redline_daily/widgets/hud_states.dart';

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

/// [seed] writes test data before the app (and its live queries) mounts;
/// writing while queries are open deadlocks under the fake test clock.
Future<DataLayer> boot(
  WidgetTester t,
  Size size, {
  AppSettings? s,
  Future<void> Function(DataLayer data)? seed,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final data = (await t.runAsync(() => DataLayer.open(AppDatabase.memory())))!;
  if (seed != null) await t.runAsync(() => seed(data));
  // The in-memory database is not closed here: drift's close() never
  // completes under the widget tester's fake clock once live queries ran.
  // Unmounting cancels the queries; the memory is freed with the test.
  addTearDown(() async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 4)); // drift cleanup + toast timers
  });
  await t.pumpWidget(
    ProviderScope(
      overrides: data.overrides,
      child: RedlineApp(settings: s),
    ),
  );
  await settle(t);
  return data;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('FrameMonitor.evaluate', () {
    test('fast frames are not slow', () {
      final s = FrameMonitor.evaluate(List.filled(180, 8000));
      expect(s.avgMs, closeTo(8, 0.01));
      expect(FrameMonitor.isSlow(s), isFalse);
    });
    test('over 25% missed frames is slow', () {
      final s = FrameMonitor.evaluate([
        ...List.filled(60, 8000),
        ...List.filled(30, 25000),
      ]);
      expect(s.slowFraction, closeTo(1 / 3, 0.01));
      expect(FrameMonitor.isSlow(s), isTrue);
    });
  });

  group('AppSettings', () {
    test('resetToDefaults restores first-run values', () {
      final s = AppSettings(crt: CrtIntensity.off)
        ..theme = ThemePref.light
        ..volume = 0.1
        ..summaryMinute = null
        ..focusMin = 50;
      s.resetToDefaults();
      expect(s.theme, ThemePref.glass);
      expect(s.volume, 0.7);
      expect(s.summaryMinute, 8 * 60);
      expect(s.focusMin, 25);
    });
    test('degrade steps down one level and stops at off', () {
      final s = AppSettings(crt: CrtIntensity.medium);
      expect(s.degradeOneStep('x'), isTrue);
      expect(s.crt, CrtIntensity.low);
      expect(s.degradeNote, 'x');
      s.degradeOneStep('x');
      expect(s.crt, CrtIntensity.off);
      expect(s.degradeOneStep('x'), isFalse);
    });
  });

  testWidgets('desktop: rail navigation, number keys, no overflow', (t) async {
    await boot(t, const Size(1280, 800));
    expect(find.text('DASH // TODAY // OVERVIEW'), findsWidgets);
    expect(find.text('LOCAL ONLY'), findsWidgets);
    await t.tap(find.text('PLAN').last);
    await settle(t);
    expect(find.text('PLAN // DAY'), findsWidgets);
    await t.sendKeyEvent(LogicalKeyboardKey.digit5);
    await settle(t);
    expect(find.text('TIMER // FOCUS'), findsWidgets);
    await t.sendKeyEvent(LogicalKeyboardKey.digit7);
    await settle(t);
    expect(find.text('CONFIG // DISPLAY'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('desktop: Ctrl+B collapses the rail', (t) async {
    final s = AppSettings(crt: CrtIntensity.off);
    await boot(t, const Size(1280, 800), s: s);
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyB);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(t);
    expect(s.railCollapsed, isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('phone: bottom bar + MORE sheet, MORE slot shows destination', (
    t,
  ) async {
    await boot(t, const Size(360, 780));
    expect(find.text('MORE'), findsWidgets);
    expect(find.text('ATTEND'), findsNothing);
    await t.tap(find.text('MORE').last);
    await settle(t);
    await t.tap(find.text('STATS').last);
    await settle(t);
    expect(find.text('STATS // OVERVIEW'), findsWidgets);
    expect(find.text('MORE'), findsNothing); // slot now labelled STATS
    expect(t.takeException(), isNull);
  });

  testWidgets('phone: back goes to DASH, then needs a second press', (t) async {
    await boot(t, const Size(360, 780));
    await t.tap(find.text('PLAN').last);
    await settle(t);
    final handled = await t.binding.handlePopRoute();
    await settle(t);
    expect(handled, isTrue);
    expect(find.text('DASH // TODAY // OVERVIEW'), findsWidgets);
    await t.binding.handlePopRoute();
    await t.pump();
    expect(find.text('PRESS BACK AGAIN TO EXIT'), findsWidgets);
    await t.pump(const Duration(seconds: 4));
  });

  testWidgets('scroll position is kept per tab', (t) async {
    await boot(t, const Size(412, 620));
    Finder dash() => find
        .descendant(
          of: find.byKey(const PageStorageKey('dash')),
          matching: find.byType(Scrollable),
        )
        .first;
    await t.drag(dash(), const Offset(0, -300));
    await settle(t);
    final before = t.state<ScrollableState>(dash()).position.pixels;
    expect(before, greaterThan(0));
    final router = GoRouter.of(t.element(find.byType(AppShell)));
    router.go('/habits');
    await settle(t);
    router.go('/');
    await settle(t);
    final after = t.state<ScrollableState>(dash()).position.pixels;
    expect(after, before);
  });

  testWidgets('light theme + reduced motion render without errors', (t) async {
    final s = AppSettings()
      ..theme = ThemePref.light
      ..reducedMotion = true;
    await boot(t, const Size(1280, 800), s: s);
    await t.tap(find.text('HABITS').last);
    await settle(t);
    expect(t.takeException(), isNull);
  });

  testWidgets('habits: due habit shows on TODAY and ticking it counts', (
    t,
  ) async {
    await boot(
      t,
      const Size(1280, 800),
      seed: (data) =>
          DriftHabitRepository(data.db, data.clock, data.deviceId).saveHabit(
            Habit(
              name: 'Drink water',
              repeat: '{"kind":"daily"}',
              startDate: LocalDate.of(DateTime.now()),
            ),
          ),
    );
    await t.tap(find.text('HABITS').last);
    await settle(t);
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await settle(t);
    expect(find.text('Drink water'), findsWidgets);
    expect(find.textContaining('0/1'), findsWidgets);
    await t.tap(find.bySemanticsLabel('Drink water').last);
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await settle(t);
    expect(find.textContaining('1/1'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('planner: quick add, carried over, done, week and grid', (
    t,
  ) async {
    final today = LocalDate.of(DateTime.now());
    await boot(
      t,
      const Size(1400, 900),
      seed: (data) async {
        final repo = DriftPlannerRepository(data.db, data.clock, data.deviceId);
        await repo.saveTask(
          PlannerTask(title: 'old report', date: today.addDays(-1)),
        );
        await repo.saveTask(
          PlannerTask(
            title: 'lab block',
            date: today,
            startMinute: 10 * 60,
            endMinute: 11 * 60,
          ),
        );
      },
    );
    await t.tap(find.text('PLAN').last);
    await settle(t);
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await settle(t);
    expect(find.text('CARRIED OVER'), findsWidgets);
    expect(find.text('old report'), findsWidgets);

    // Quick add: type + Enter.
    await t.tap(find.byType(EditableText).first);
    await t.enterText(find.byType(EditableText).first, 'maths sheet');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await settle(t);
    expect(find.text('maths sheet'), findsWidgets);

    // Week view and hour grid render.
    await t.tap(find.text('WEEK').last);
    await settle(t);
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await settle(t);
    expect(find.text('lab block'), findsWidgets);
    await t.tap(find.text('DAY').last);
    await settle(t);
    await t.tap(find.text('GRID').last);
    await settle(t);
    expect(find.textContaining('10:00-11:00'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('timer: START asks for a label, mini-bar on other tabs', (
    t,
  ) async {
    await boot(t, const Size(1400, 900));
    await t.tap(find.text('TIMER').first);
    await settle(t);
    await t.tap(find.text('START').last);
    await settle(t);
    expect(find.text('PAUSE'), findsNothing); // nothing runs without a label
    await t.enterText(find.byType(EditableText).last, 'physics');
    await t.tap(find.text('START FOCUS').last);
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await settle(t);
    expect(find.text('PHYSICS'), findsWidgets);
    expect(find.text('PAUSE'), findsWidgets);
    await t.tap(find.text('PLAN').last);
    await settle(t);
    expect(find.textContaining('FOCUS 1/4'), findsWidgets); // mini-bar
    // Stop it so no timers are left running.
    await t.tap(find.text('TIMER').first);
    await settle(t);
    await t.tap(find.text('PAUSE').last);
    await settle(t);
    await t.tap(find.text('RESET').last);
    await settle(t);
    expect(t.takeException(), isNull);
  });

  testWidgets('dashboard and every stats tab render', (t) async {
    final today = LocalDate.of(DateTime.now());
    await boot(
      t,
      const Size(1400, 900),
      seed: (data) async {
        final h = DriftHabitRepository(data.db, data.clock, data.deviceId);
        final id = await h.saveHabit(
          Habit(
            name: 'Read',
            repeat: '{"kind":"daily"}',
            startDate: today.addDays(-10),
          ),
        );
        for (var i = 1; i <= 5; i++) {
          await h.setEntry(id, today.addDays(-i), value: 1, completed: true);
        }
      },
    );
    await settle(t);
    expect(find.text('LEVEL 1'), findsWidgets);
    expect(find.text('0/1'), findsWidgets); // today's habits
    expect(find.text('0'), findsWidgets); // empty days read 0
    await t.tap(find.text('STATS').last);
    await settle(t);
    for (final tab in [
      'OVERVIEW',
      'REPORT',
      'HABITS',
      'FOCUS',
      'ATTENDANCE',
      'RANK',
    ]) {
      await t.tap(find.text(tab).last);
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await settle(t);
    }
    expect(find.text('RANK // STATS'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('settings: search filters panels, preview switches theme', (
    t,
  ) async {
    final s = AppSettings(crt: CrtIntensity.off);
    await boot(t, const Size(1280, 900), s: s);
    await t.sendKeyEvent(LogicalKeyboardKey.digit7);
    await settle(t);
    expect(find.text('SEARCH SETTINGS'), findsWidgets);
    await t.enterText(find.byType(EditableText).first, 'wipe');
    await settle(t);
    expect(find.text('WIPE DATA'), findsWidgets);
    expect(find.text('AUDIO'), findsNothing);
    await t.enterText(find.byType(EditableText).first, 'zzzz');
    await settle(t);
    expect(find.textContaining('NO SETTING MATCHES'), findsOneWidget);
    await t.tap(find.text('CLEAR').last);
    await settle(t);
    await t.tap(find.bySemanticsLabel('PREVIEW LIGHT'));
    await settle(t);
    expect(s.theme, ThemePref.light);
    expect(t.takeException(), isNull);
  });

  testWidgets('habits: empty state shows a call to action', (t) async {
    await boot(t, const Size(1280, 800), s: AppSettings(crt: CrtIntensity.off));
    await t.tap(find.text('HABITS').last);
    await settle(t);
    expect(find.text('NO HABITS LOADED'), findsWidgets);
    expect(find.text('ADD ONE HABIT. SMALL BEATS NOTHING.'), findsWidgets);
    expect(find.byType(LowPolyScene), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('error state: RETRY calls back, DETAILS toggles the error', (
    t,
  ) async {
    var retries = 0;
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: HudTheme(
            colors: HudColors.dark,
            compact: false,
            child: HudErrorState(
              detail: StateError('disk on fire'),
              onRetry: () => retries++,
            ),
          ),
        ),
      ),
    );
    await t.pump();
    expect(find.textContaining('LOAD FAILED'), findsWidgets);
    expect(find.textContaining('disk on fire'), findsNothing);
    await t.tap(find.text('DETAILS').last);
    await t.pump();
    expect(find.textContaining('disk on fire'), findsWidgets);
    await t.tap(find.text('HIDE DETAILS').last);
    await t.pump();
    expect(find.textContaining('disk on fire'), findsNothing);
    await t.tap(find.text('RETRY').last);
    await t.pump();
    expect(retries, 1);
  });

  for (final (label, size, scale, theme) in [
    ('phone 360 at 1.3x text', const Size(360, 740), 1.3, ThemePref.dark),
    (
      'phone 360 light at 1.3x text',
      const Size(360, 740),
      1.3,
      ThemePref.light,
    ),
    (
      'phone 360 glass at 1.3x text',
      const Size(360, 740),
      1.3,
      ThemePref.glass,
    ),
    ('desktop glass', const Size(1280, 800), 1.0, ThemePref.glass),
    ('4K desktop', const Size(3840, 2160), 1.0, ThemePref.dark),
  ]) {
    testWidgets('layout: every screen fits, $label', (t) async {
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final s = AppSettings(crt: CrtIntensity.off)..theme = theme;
      final today = LocalDate.of(DateTime.now());
      await boot(
        t,
        size,
        s: s,
        seed: (data) async {
          final h = DriftHabitRepository(data.db, data.clock, data.deviceId);
          final id = await h.saveHabit(
            Habit(
              name: 'Read twenty pages of the textbook every evening',
              repeat: '{"kind":"daily"}',
              startDate: today.addDays(-10),
              goalType: GoalType.count,
              goalTarget: 20,
            ),
          );
          for (var i = 1; i <= 5; i++) {
            await h.setEntry(id, today.addDays(-i), value: 20, completed: true);
          }
        },
      );
      final router = GoRouter.of(t.element(find.byType(AppShell)));
      for (final path in [
        '/',
        '/habits',
        '/plan',
        '/attendance',
        '/timer',
        '/stats',
        '/settings',
      ]) {
        router.go(path);
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await settle(t);
        expect(t.takeException(), isNull, reason: '$path ($label)');
      }
    });
  }
}
