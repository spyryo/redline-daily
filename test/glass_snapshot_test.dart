// Renders the glass theme to build/glass_snapshots/*.png for a visual
// check. Skipped in normal runs; render with:
//   flutter test test/glass_snapshot_test.dart --update-goldens (with SNAPSHOTS=1 set in the environment)
@Tags(['snapshot'])
library;

import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:redline_daily/app/app_shell.dart';
import 'package:redline_daily/app/settings.dart';
import 'package:redline_daily/data/db/database.dart';
import 'package:redline_daily/data/drift_repositories.dart';
import 'package:redline_daily/data/models.dart';
import 'package:redline_daily/data/providers.dart';
import 'package:redline_daily/domain/dates.dart';
import 'package:redline_daily/main.dart';
import 'package:redline_daily/theme/crt_settings.dart';

final _enabled = Platform.environment['SNAPSHOTS'] == '1';

Future<void> _font() async {
  final l = FontLoader('VCR')
    ..addFont(rootBundle.load('assets/fonts/VCR_OSD_MONO_1.001.ttf'));
  await l.load();
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  for (final (name, size, path) in [
    ('phone_dash', const Size(412, 900), '/'),
    ('phone_habits', const Size(412, 900), '/habits'),
    ('desk_dash', const Size(1440, 900), '/'),
    ('desk_settings', const Size(1440, 900), '/settings'),
  ]) {
    testWidgets('glass $name', skip: !_enabled, (t) async {
      await t.runAsync(_font);
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final data = (await t.runAsync(
        () => DataLayer.open(AppDatabase.memory()),
      ))!;
      final today = LocalDate.of(DateTime.now());
      await t.runAsync(() async {
        final h = DriftHabitRepository(data.db, data.clock, data.deviceId);
        for (final (i, n) in ['Read 20 pages', 'Drink water', 'Gym'].indexed) {
          final id = await h.saveHabit(
            Habit(
              name: n,
              repeat: '{"kind":"daily"}',
              startDate: today.addDays(-12),
            ),
          );
          for (var d = 1; d <= 6 + i; d++) {
            await h.setEntry(id, today.addDays(-d), value: 1, completed: true);
          }
        }
      });
      final s = AppSettings(crt: CrtIntensity.off)..theme = ThemePref.glass;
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
      GoRouter.of(t.element(find.byType(AppShell))).go(path);
      for (var i = 0; i < 6; i++) {
        await t.runAsync(() async {
          // Let the photo decode for real.
          for (final e in find.byType(Image).evaluate()) {
            await precacheImage((e.widget as Image).image, e);
          }
          await Future<void>.delayed(const Duration(milliseconds: 60));
        });
        await t.pump(const Duration(milliseconds: 400));
      }
      await t.pump(const Duration(seconds: 2));
      final dir = Directory('build/glass_snapshots')
        ..createSync(recursive: true);
      await expectLater(
        find.byType(RedlineApp),
        matchesGoldenFile('../${dir.path}/$name.png'),
      );
    });
  }
}
