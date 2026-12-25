import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:redline_daily/app/settings.dart';
import 'package:redline_daily/data/db/database.dart';
import 'package:redline_daily/data/drift_repositories.dart';
import 'package:redline_daily/data/models.dart';
import 'package:redline_daily/data/providers.dart';
import 'package:redline_daily/domain/dates.dart';
import 'package:redline_daily/domain/report.dart' show dueRecaps;
import 'package:redline_daily/domain/widget_snapshot.dart';
import 'package:redline_daily/features/desktop_widget/desktop_widget.dart';
import 'package:redline_daily/features/report/report_view.dart';
import 'package:redline_daily/main.dart';
import 'package:redline_daily/platform/widget_sync.dart';
import 'package:redline_daily/theme/crt_settings.dart';

class _FakeWindow implements WidgetWindow {
  final log = <String>[];
  @override
  Future<void> shrink() async => log.add('shrink');
  @override
  Future<void> restore() async => log.add('restore');
  @override
  Future<void> drag() async => log.add('drag');
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await t.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('redline/native'),
        (_) async => null,
      );
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final today = LocalDate.of(DateTime.now());

  test('a widget tick is stored like a tick in the app', () async {
    final data = await DataLayer.open(AppDatabase.memory());
    addTearDown(data.db.close);
    final repo = DriftHabitRepository(data.db, data.clock, data.deviceId);
    final gym = await repo.saveHabit(
      Habit(name: 'Gym', repeat: '{"kind":"daily"}', startDate: today),
    );
    final water = await repo.saveHabit(
      Habit(
        name: 'Water',
        repeat: '{"kind":"daily"}',
        startDate: today,
        goalType: GoalType.count,
        goalTarget: 8,
      ),
    );
    Future<HabitEntry?> entry(String id) async =>
        (await repo.entriesFor(id, today, today)).firstOrNull;

    await applyWidgetTick(repo, WidgetTick(gym, today, true));
    expect((await entry(gym))?.completed, isTrue);
    await applyWidgetTick(repo, WidgetTick(gym, today, false));
    expect((await entry(gym))?.completed ?? false, isFalse);

    // A counted habit fills to its goal and is never wiped from a widget.
    await applyWidgetTick(repo, WidgetTick(water, today, true));
    expect((await entry(water))?.value, 8);
    await applyWidgetTick(repo, WidgetTick(water, today, false));
    expect((await entry(water))?.value, 8);

    // A habit deleted meanwhile is ignored.
    await applyWidgetTick(repo, WidgetTick('gone', today, true));
  });

  Future<DataLayer> boot(
    WidgetTester t, {
    required Size size,
    _FakeWindow? window,
    bool recaps = false,
    Future<void> Function(DataLayer)? seed,
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final data = (await t.runAsync(
      () => DataLayer.open(AppDatabase.memory()),
    ))!;
    if (seed != null) await t.runAsync(() => seed(data));
    addTearDown(() async {
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 4));
    });
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          ...data.overrides,
          if (window != null) widgetWindowProvider.overrideWithValue(window),
          recapsEnabledProvider.overrideWithValue(recaps),
        ],
        child: RedlineApp(settings: AppSettings(crt: CrtIntensity.off)),
      ),
    );
    await _settle(t);
    return data;
  }

  Future<void> seedGym(DataLayer data) async {
    final repo = DriftHabitRepository(data.db, data.clock, data.deviceId);
    final id = await repo.saveHabit(
      Habit(
        name: 'Gym',
        repeat: '{"kind":"daily"}',
        startDate: today.addDays(-70),
      ),
    );
    for (var i = 1; i < 70; i++) {
      await repo.setEntry(id, today.addDays(-i), value: 1, completed: true);
    }
  }

  testWidgets('desktop widget: shrinks, ticks a habit, expands', (t) async {
    final w = _FakeWindow();
    await boot(t, size: const Size(1280, 800), window: w, seed: seedGym);
    await t.tap(find.bySemanticsLabel('DESKTOP WIDGET'));
    t.view.physicalSize = kWidgetWindowSize;
    await _settle(t);
    expect(w.log, ['shrink']);
    expect(find.byType(DesktopWidgetView), findsOneWidget);
    expect(find.text('0/1'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.tap(find.text('Gym'));
    await _settle(t);
    expect(find.text('1/1'), findsOneWidget);
    await t.drag(find.textContaining('LEVEL').last, const Offset(40, 40));
    await t.tap(find.bySemanticsLabel('OPEN FULL APP'));
    t.view.physicalSize = const Size(1280, 800);
    await _settle(t);
    expect(w.log, ['shrink', 'drag', 'restore']);
    expect(find.byType(DesktopWidgetView), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('recaps pop up once each, and not again', (t) async {
    final data = await boot(
      t,
      size: const Size(412, 900),
      recaps: true,
      seed: seedGym,
    );
    await t.pump(const Duration(seconds: 3));
    var shown = 0;
    for (var i = 0; i < 4; i++) {
      await _settle(t);
      if (find.text('CLOSE').evaluate().isEmpty) break;
      shown++;
      expect(t.takeException(), isNull);
      await t.tap(find.text('CLOSE').last);
    }
    expect(shown, dueRecaps(today).length);
    await _settle(t);
    final (week, month) = (await t.runAsync(
      () async => (
        await data.settings.get(kSeenWeekKey),
        await data.settings.get(kSeenMonthKey),
      ),
    ))!;
    expect(week, isNotNull);
    // The monthly one only comes in the first week of a month.
    expect(month, today.day <= 7 ? isNotNull : isNull);
  });
}
