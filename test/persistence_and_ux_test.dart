import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:redline_daily/data/db/database.dart';
import 'package:redline_daily/data/drift_repositories.dart';
import 'package:redline_daily/data/models.dart';
import 'package:redline_daily/domain/dates.dart';
import 'package:redline_daily/effects/motion_widgets.dart';
import 'package:redline_daily/features/timer/timer_widgets.dart';
import 'package:redline_daily/theme/tokens.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('on-disk SQLite preserves all user progress across restarts', () async {
    final dir = await Directory.systemTemp.createTemp('redline_persist_test_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final dbFile = File(p.join(dir.path, 'redline_daily.sqlite'));
    final clock = FakeClock(DateTime.utc(2026, 12, 16, 10));
    const today = LocalDate(2026, 12, 16);

    // Session 1: write habits, entries, tasks, study sessions, attendance, settings.
    final db1 = AppDatabase(NativeDatabase(dbFile));
    final habits1 = DriftHabitRepository(db1, clock, 'pc-1');
    final planner1 = DriftPlannerRepository(db1, clock, 'pc-1');
    final study1 = DriftStudyRepository(db1, clock, 'pc-1');
    final attend1 = DriftAttendanceRepository(db1, clock, 'pc-1');
    final settings1 = DriftSettingsRepository(db1, clock);

    final habitId = await habits1.saveHabit(
      const Habit(
        name: 'Morning Run',
        repeat: '{"kind":"daily"}',
        startDate: today,
      ),
    );
    await habits1.setEntry(habitId, today, value: 1, completed: true);

    final taskId = await planner1.saveTask(
      const PlannerTask(title: 'Ship v1.0.0', date: today, priority: 1),
    );
    await planner1.setDone(taskId, true);

    final subjId = await study1.saveSubject(
      const Subject(name: 'PHYSICS', accent: 'info'),
    );
    await study1.saveSession(
      StudySession(
        subjectId: subjId,
        mode: StudyMode.pomodoro,
        startUtc: clock.nowUtcMs() - 1500000,
        endUtc: clock.nowUtcMs(),
        accumulatedMs: 1500000,
        date: today,
      ),
    );

    await attend1.setStatus(today, AttendanceStatus.present);
    await settings1.set('theme', 'slate');

    await db1.close();
    expect(await dbFile.exists(), isTrue);

    // Session 2: reopen the exact same SQLite file and verify zero data loss.
    final db2 = AppDatabase(NativeDatabase(dbFile));
    addTearDown(db2.close);
    final habits2 = DriftHabitRepository(db2, clock, 'pc-1');
    final planner2 = DriftPlannerRepository(db2, clock, 'pc-1');
    final study2 = DriftStudyRepository(db2, clock, 'pc-1');
    final attend2 = DriftAttendanceRepository(db2, clock, 'pc-1');
    final settings2 = DriftSettingsRepository(db2, clock);

    final savedHabit = await habits2.getHabit(habitId);
    expect(savedHabit?.name, 'Morning Run');
    final entries = await habits2.entriesFor(habitId, today, today);
    expect(entries.length, 1);
    expect(entries.first.value, 1);
    expect(entries.first.completed, isTrue);

    final tasks = await planner2.watchRange(today, today).first;
    expect(tasks.length, 1);
    expect(tasks.first.title, 'Ship v1.0.0');
    expect(tasks.first.done, isTrue);

    final sessions = await study2.watchSessions(today, today).first;
    expect(sessions.length, 1);
    expect(sessions.first.accumulatedMs, 1500000);

    final att = await attend2.watchRange(today, today).first;
    expect(att.length, 1);
    expect(att.first.status, AttendanceStatus.present);

    expect(await settings2.get('theme'), 'slate');
  });

  testWidgets('CelebrationBurst and animated SegmentRing render cleanly', (
    tester,
  ) async {
    var count = 0;
    late StateSetter setOuter;
    const colors = HudColors.dark;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: HudTheme(
          colors: colors,
          compact: false,
          child: StatefulBuilder(
            builder: (context, setState) {
              setOuter = setState;
              return Center(
                child: CelebrationBurst(
                  triggerCount: count,
                  color: colors.live,
                  label: 'FOCUS COMPLETE',
                  child: SegmentRing(
                    progress: 0.65,
                    color: colors.live,
                    off: colors.dim,
                    flicker: 0.7,
                    running: true,
                    pulse: 0.4,
                    child: const Text('12:34'),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    setOuter(() => count = 1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('FOCUS COMPLETE'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 900));
  });
}
