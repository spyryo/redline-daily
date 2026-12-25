// Renders the glass theme to build/glass_snapshots/*.png for a visual
// check. Skipped in normal runs; render with:
//   flutter test test/glass_snapshot_test.dart --update-goldens (with SNAPSHOTS=1 set in the environment)
@Tags(['snapshot'])
library;

import 'dart:async';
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
import 'package:redline_daily/effects/focus_success.dart';
import 'package:redline_daily/features/desktop_widget/desktop_widget.dart';
import 'package:redline_daily/features/timer/timer_widgets.dart';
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
    for (final (n, p) in [
      ('dash', '/'),
      ('habits', '/habits'),
      ('plan', '/plan'),
      ('attend', '/attendance'),
      ('timer', '/timer'),
      ('label', '/timer'),
      ('success', '/timer'),
      ('stats', '/stats'),
      ('report', '/stats'),
      ('rank', '/stats'),
      ('story', '/stats'),
      ('settings', '/settings'),
    ]) ...[
      ('phone_$n', const Size(412, 900), p),
      ('desk_$n', const Size(1440, 900), p),
    ],
    ('widget', kWidgetWindowSize, '/'),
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
        final study = DriftStudyRepository(data.db, data.clock, data.deviceId);
        final phy = await study.saveSubject(const Subject(name: 'PHYSICS'));
        final code = await study.saveSubject(const Subject(name: 'CODING'));
        final att = DriftAttendanceRepository(
          data.db,
          data.clock,
          data.deviceId,
        );
        for (var d = 0; d < 14; d++) {
          final day = today.addDays(-d);
          if (d % 4 != 3) {
            final at = DateTime(day.year, day.month, day.day, 9);
            await study.saveSession(
              StudySession(
                subjectId: d.isEven ? phy : code,
                startUtc: at.toUtc().millisecondsSinceEpoch,
                endUtc: at
                    .add(Duration(minutes: 40 + d * 9))
                    .toUtc()
                    .millisecondsSinceEpoch,
                accumulatedMs: (40 + d * 9) * 60000,
                mode: StudyMode.pomodoro,
                date: day,
              ),
            );
          }
          if (d.isOdd) {
            await att.setStatus(
              day,
              d == 5 ? AttendanceStatus.absent : AttendanceStatus.present,
            );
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
      Future<void> tap(String label) async {
        await t.tap(find.text(label).last);
        for (var i = 0; i < 4; i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 60)),
          );
          await t.pump(const Duration(milliseconds: 400));
        }
        await t.pump(const Duration(seconds: 1));
      }

      if (name == 'widget') {
        unawaited(
          Navigator.of(
            t.element(find.byType(AppShell)),
            rootNavigator: true,
          ).push(
            PageRouteBuilder<void>(
              pageBuilder: (_, _, _) => const DesktopWidgetView(),
            ),
          ),
        );
        await t.pump();
        await t.pump(const Duration(seconds: 1));
      }
      if (name.endsWith('_label')) await tap('START');
      if (name.endsWith('_success')) {
        showFocusSuccess(
          t.element(find.byType(TimerRing)),
          title: 'FOCUS COMPLETE',
          label: 'PHYSICS',
          ms: 50 * 60000,
        );
        await t.pump();
        await t.pump(const Duration(milliseconds: 1250));
      }
      if (name.endsWith('_rank')) await tap('RANK');
      if (name.endsWith('_report') || name.endsWith('_story')) {
        await tap('REPORT');
      }
      if (name.endsWith('_story')) await tap('SAVE FOR STORIES');
      final dir = Directory('build/glass_snapshots')
        ..createSync(recursive: true);
      await expectLater(
        find.byType(RedlineApp),
        matchesGoldenFile('../${dir.path}/$name.png'),
      );
    });
  }
}
