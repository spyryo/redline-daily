import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:redline_daily/app/settings.dart';
import 'package:redline_daily/data/db/database.dart';
import 'package:redline_daily/data/drift_repositories.dart';
import 'package:redline_daily/data/models.dart';
import 'package:redline_daily/data/providers.dart';
import 'package:redline_daily/domain/dates.dart';
import 'package:redline_daily/main.dart';
import 'package:redline_daily/theme/crt_settings.dart';
import 'package:redline_daily/theme/tokens.dart';
import 'package:redline_daily/widgets/hud_pickers.dart';

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

Future<DataLayer> _boot(
  WidgetTester t, {
  AppSettings? s,
  Future<void> Function(DataLayer data)? seed,
}) async {
  t.view.physicalSize = const Size(1280, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final data = (await t.runAsync(() => DataLayer.open(AppDatabase.memory())))!;
  if (seed != null) await t.runAsync(() => seed(data));
  addTearDown(() async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 4));
  });
  await t.pumpWidget(
    ProviderScope(
      overrides: data.overrides,
      child: RedlineApp(settings: s),
    ),
  );
  await _settle(t);
  return data;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  testWidgets('slate theme renders habits today hero and week strip', (
    t,
  ) async {
    final s = AppSettings(crt: CrtIntensity.off)..theme = ThemePref.slate;
    final today = LocalDate.of(DateTime.now());
    await _boot(
      t,
      s: s,
      seed: (data) =>
          DriftHabitRepository(data.db, data.clock, data.deviceId).saveHabit(
            Habit(
              name: 'Morning stretch',
              repeat: '{"kind":"daily"}',
              startDate: today.addDays(-3),
            ),
          ),
    );
    await t.tap(find.text('HABITS').last);
    await _settle(t);
    expect(find.text('TODAY // PROGRESS'), findsWidgets);
    expect(find.text('Morning stretch'), findsWidgets);

    // Tap yesterday on the 7-day strip and jump back to today.
    final yesterday = today.addDays(-1);
    await t.tap(find.bySemanticsLabel(yesterday.key));
    await _settle(t);
    expect(find.text('JUMP TO TODAY'), findsOneWidget);
    await t.tap(find.text('JUMP TO TODAY'));
    await _settle(t);
    expect(find.text('JUMP TO TODAY'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('habit editor quick template pre-fills count habit', (t) async {
    await _boot(t, s: AppSettings(crt: CrtIntensity.off));
    await t.tap(find.text('HABITS').last);
    await _settle(t);
    await t.tap(find.text('+ NEW HABIT').last);
    await _settle(t);
    expect(find.text('QUICK TEMPLATES'), findsOneWidget);
    await t.tap(find.text('WATER 8X'));
    await _settle(t);
    expect(find.text('Drink water'), findsOneWidget);
    await t.ensureVisible(find.text('SAVE').last);
    await _settle(t);
    await t.tap(find.text('SAVE').last);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await _settle(t);
    expect(find.text('Drink water'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('timer quick presets work and START asks for a label', (t) async {
    final s = AppSettings(crt: CrtIntensity.off);
    await _boot(t, s: s);
    await t.tap(find.text('TIMER').first);
    await _settle(t);
    await t.tap(find.text('45M'));
    await _settle(t);
    expect(s.focusMin, 45);
    await t.tap(find.text('START').last);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await _settle(t);
    expect(find.text('START FOCUS'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('visual time picker returns selected preset and clear', (
    t,
  ) async {
    t.view.physicalSize = const Size(1280, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    TimePickResult? result;
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Builder(
          builder: (rootCtx) => MediaQuery(
            data: MediaQuery.of(rootCtx).copyWith(disableAnimations: true),
            child: HudTheme(
              colors: HudColors.slate,
              compact: false,
              child: Builder(
                builder: (ctx) => Navigator(
                  onGenerateRoute: (_) => PageRouteBuilder<void>(
                    pageBuilder: (pageCtx, _, _) => Center(
                      child: GestureDetector(
                        onTap: () async {
                          result = await showHudTimePicker(
                            pageCtx,
                            initialMinute: 9 * 60,
                            allowClear: true,
                          );
                        },
                        child: const Text('OPEN'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('OPEN'));
    await _settle(t);
    await t.tap(find.text('15:00'));
    await _settle(t);
    await t.tap(find.text('CONFIRM'));
    await _settle(t);
    expect(result?.minute, 15 * 60);

    await t.tap(find.text('OPEN'));
    await _settle(t);
    await t.tap(find.text('CLEAR'));
    await _settle(t);
    expect(result, isNotNull);
    expect(result!.minute, isNull);
  });
}
