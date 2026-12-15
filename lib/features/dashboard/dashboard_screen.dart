import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/settings.dart';
import '../../audio/sound_service.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/dates.dart';
import '../../domain/planner_logic.dart';
import '../../domain/rank.dart';
import '../../domain/repeat_rule.dart' show weekdayNames;
import '../../domain/stats.dart';
import '../../domain/timer_engine.dart';
import '../../effects/motion_widgets.dart';
import '../../effects/rank_slam.dart' show rankColor;
import '../../effects/shake.dart';
import '../../l10n/strings.dart';
import '../../theme/chamfer.dart';
import '../../theme/glow.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_icons.dart';
import '../../widgets/hud_panel.dart';
import '../../widgets/interactive.dart';
import '../../widgets/paint_utils.dart';
import '../attendance/attendance_screen.dart'
    show allAttendanceProvider, statusColor, statusLabel;
import '../habits/habit_providers.dart';
import '../habits/habit_row.dart';
import '../planner/planner_providers.dart';
import '../planner/task_widgets.dart' show priorityColor;
import '../stats/stats_providers.dart';
import '../timer/timer_controller.dart';
import '../../render3d/model_view.dart';

/// 01 DASH (spec 16.2): today at a glance.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final compact = HudTheme.of(context).compact;
    final width = MediaQuery.sizeOf(context).width;
    final gap = compact ? Sp.s3 : Sp.s4;
    final today = ref.watch(todayProvider).value;
    if (today == null) return const Center(child: HudLoading(text: S.loading));

    const rank = _RankPanel();
    final habits = _HabitsPanel(today: today);
    final attend = _AttendPanel(today: today);
    final next = _NextUpPanel(today: today);
    const timer = _TimerPanel();
    const streak = _StreakPanel();
    final week = _WeekStrip(today: today);

    Widget row(List<(int, Widget)> cells) => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, (flex, w)) in cells.indexed) ...[
            if (i > 0) SizedBox(width: gap),
            Expanded(flex: flex, child: w),
          ],
        ],
      ),
    );

    final List<Widget> rows;
    if (compact) {
      rows = [rank, habits, attend, next, timer, streak, week];
    } else if (width >= 1200) {
      // 12-column grid: rank 4, habits 5, attendance 3.
      rows = [
        row([(4, rank), (5, habits), (3, attend)]),
        row([(5, next), (4, timer), (3, streak)]),
        week,
      ];
    } else {
      // 8 columns.
      rows = [
        row([(4, rank), (4, attend)]),
        habits,
        row([(4, next), (4, timer)]),
        row([(8, streak)]),
        week,
      ];
    }
    return ListView(
      key: const PageStorageKey('dash'),
      padding: EdgeInsets.all(compact ? Sp.s3 : Sp.s5),
      children: [
        for (final (i, r) in rows.indexed) ...[
          if (i > 0) SizedBox(height: gap),
          r,
        ],
      ],
    );
  }
}

Widget _open(BuildContext context, String path) => Interactive(
  onTap: () => context.go(path),
  semanticLabel: 'OPEN $path',
  builder: (context, s) {
    final c = HudColors.of(context);
    return Padding(
      padding: const EdgeInsets.all(Sp.s1),
      child: HudIcon(
        HudIconData.chevronRight,
        size: 16,
        color: s.hovered ? c.primaryHot : c.primary,
      ),
    );
  },
);

// -------------------------------------------------------------------- rank

class _RankPanel extends ConsumerStatefulWidget {
  const _RankPanel();
  @override
  ConsumerState<_RankPanel> createState() => _RankPanelState();
}

class _RankPanelState extends ConsumerState<_RankPanel> {
  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final compact = HudTheme.of(context).compact;
    final score = ref.watch(styleScoreProvider);
    if (score == null) {
      return const HudPanel.hero(
        title: S.rank,
        child: HudLoading(text: S.loading),
      );
    }
    final col = rankColor(c, score.rank);
    final emblem = SlamIn(
      child: ModelView(
        'rank_${score.rank.name}',
        color: col,
        size: compact ? 72 : 110,
        // SSS gets the stronger glow (spec 17.4b).
        glow: score.rank == Rank.sss ? GlowLevel.g3 : GlowLevel.g2,
        semanticLabel: '${S.rank} ${score.rank.label}',
      ),
    );
    final letter = SlamIn(
      delay: const Duration(milliseconds: 40),
      child: Glow(
        level: GlowLevel.g3,
        child: Text(
          score.rank.label,
          style: t.display.style.copyWith(
            color: col,
            fontSize: compact ? 56 : 80,
            height: 1,
          ),
        ),
      ),
    );
    final meter = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Wraps on narrow phones instead of overflowing.
        Wrap(
          spacing: Sp.s2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            HudText(S.score, style: t.caption),
            TickUp(
              value: score.score,
              builder: (v) => HudText(
                v.floor().toString().padLeft(2, '0'),
                style: t.numberBig,
                color: col,
              ),
            ),
          ],
        ),
        const SizedBox(height: Sp.s2),
        SegmentedBar(value: score.toNext, segments: 10),
        const SizedBox(height: Sp.s1),
        HudText(
          score.rank.next == null
              ? S.maxRank
              : S.nextRank(score.rank.next!.label, score.rank.next!.minScore),
          style: t.caption,
        ),
      ],
    );
    return HudPanel.hero(
      title: S.rank,
      action: _open(context, '/stats'),
      child: SweepOnce(
        child: compact
            ? Row(
                children: [
                  emblem,
                  const SizedBox(width: Sp.s3),
                  letter,
                  const SizedBox(width: Sp.s4),
                  Expanded(child: meter),
                ],
              )
            : Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      emblem,
                      const SizedBox(width: Sp.s4),
                      letter,
                    ],
                  ),
                  const SizedBox(height: Sp.s3),
                  meter,
                ],
              ),
      ),
    );
  }
}

// ------------------------------------------------------------------ habits

class _HabitsPanel extends ConsumerWidget {
  const _HabitsPanel({required this.today});
  final LocalDate today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final views = ref.watch(habitViewsProvider).value ?? const <HabitView>[];
    final due = views.where((v) => v.dueToday).toList()
      ..sort((a, b) => (a.doneToday ? 1 : 0) - (b.doneToday ? 1 : 0));
    final done = due.where((v) => v.doneToday).length;
    final allDone = due.isNotEmpty && done == due.length;
    return HudPanel(
      title: S.dashHabits,
      lamp: allDone ? LampState.live : LampState.idle,
      action: _open(context, '/habits'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              HudText(
                allDone ? S.allClear : '${S.done} $done/${due.length}',
                style: t.label,
                color: allDone ? c.live : c.primary,
              ),
              const SizedBox(width: Sp.s3),
              Expanded(
                child: SegmentedBar(value: due.isEmpty ? 0 : done / due.length),
              ),
            ],
          ),
          const SizedBox(height: Sp.s2),
          if (views.isEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: HudButton(
                label: S.newHabit,
                onPressed: () => context.go('/habits'),
              ),
            )
          else if (due.isEmpty)
            HudText(S.noneDue, style: t.caption),
          for (final (i, v) in due.take(6).indexed)
            StaggerIn(
              key: ValueKey(v.id),
              index: i,
              child: HabitRow(view: v, onOpen: () => context.go('/habits')),
            ),
          if (due.length > 6) HudText('+${due.length - 6}', style: t.caption),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------- attendance

class _AttendPanel extends ConsumerWidget {
  const _AttendPanel({required this.today});
  final LocalDate today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final days =
        ref.watch(allAttendanceProvider).value ?? const <AttendanceDay>[];
    final current = days.where((d) => d.date == today).firstOrNull?.status;
    final sum = ref.watch(attendanceSummaryProvider);
    final pct = sum?.percent;
    final low = sum?.belowTarget ?? false;
    final settings = AppSettingsScope.of(context);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HudText(S.markToday, style: t.caption),
        const SizedBox(height: Sp.s2),
        Wrap(
          spacing: Sp.s1,
          runSpacing: Sp.s1,
          children: [
            for (final s in AttendanceStatus.values)
              _MiniStatus(
                status: s,
                selected: s == current,
                onTap: () async {
                  final repo = ref.read(attendanceRepositoryProvider);
                  SoundScope.of(context).play(Sfx.uiClick);
                  final shake = Shaker.handle(context);
                  s == current
                      ? await repo.clear(today)
                      : await repo.setStatus(today, s);
                  if (s == AttendanceStatus.present && s != current) shake();
                },
              ),
          ],
        ),
        const SizedBox(height: Sp.s3),
        HudText(S.overall, style: t.caption),
        TickUp(
          value: pct ?? 0,
          builder: (v) => HudText(
            pct == null ? '--.-%' : '${v.toStringAsFixed(1)}%',
            style: t.numberBig,
            color: pct == null ? c.dim : (low ? c.alarm : c.live),
          ),
        ),
        HudText(
          '${S.target(settings.targetPercent)}  ${low ? '' : 'OK'}',
          style: t.caption,
          color: low ? c.alarm : c.primary,
        ),
      ],
    );
    return low
        ? HudPanel.alarm(
            title: S.dashAttendance,
            action: _open(context, '/attendance'),
            child: content,
          )
        : HudPanel(
            title: S.dashAttendance,
            lamp: current == null ? LampState.idle : LampState.live,
            action: _open(context, '/attendance'),
            child: content,
          );
  }
}

class _MiniStatus extends StatelessWidget {
  const _MiniStatus({
    required this.status,
    required this.selected,
    required this.onTap,
  });
  final AttendanceStatus status;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final col = statusColor(c, status);
    return Interactive(
      onTap: onTap,
      semanticLabel: statusLabel(status),
      toggled: selected,
      builder: (context, s) => CustomPaint(
        painter: ChamferFramePainter(
          fill: selected
              ? col
              : (s.hovered
                    ? col.withValues(alpha: 0.12)
                    : c.bg.withValues(alpha: 0)),
          frame: col,
          frameWidth: selected ? Stroke.heavy : Stroke.normal,
          cut: Chamfer.s,
          corners: Corners.signature,
        ),
        child: SizedBox(
          height: HudTheme.of(context).compact ? 44 : 34,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Sp.s2),
            child: Center(
              widthFactor: 1,
              child: HudText(
                statusLabel(status).substring(0, 3),
                style: t.label,
                color: selected ? c.onFill : col,
                glow: GlowLevel.none,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------- next up

class _NextUpPanel extends ConsumerWidget {
  const _NextUpPanel({required this.today});
  final LocalDate today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final tasks =
        ref.watch(tasksInRangeProvider((today, today))).value ??
        const <PlannerTask>[];
    final carried =
        ref.watch(carriedOverProvider(today)).value ?? const <PlannerTask>[];
    final now = DateTime.now();
    final nowMin = now.hour * 60 + now.minute;
    final open = tasks.where((x) => !x.done).toList()
      ..sort((a, b) {
        // Upcoming timed tasks first, then untimed by priority.
        final sa = a.startMinute, sb = b.startMinute;
        int key(int? m) => m == null ? 99999 : (m < nowMin ? 50000 + m : m);
        final k = key(sa) - key(sb);
        return k != 0 ? k : a.priority - b.priority;
      });
    return HudPanel(
      title: S.dashNextUp,
      lamp: open.isEmpty ? LampState.idle : LampState.live,
      action: _open(context, '/plan'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (carried.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: Sp.s1),
              child: HudText(
                '${S.carriedOver} [${carried.length}]',
                style: t.caption,
                color: c.primaryHot,
              ),
            ),
          if (open.isEmpty)
            HudText(
              tasks.isEmpty ? S.nothingPlanned : S.dayClear,
              style: t.label,
              color: tasks.isEmpty ? c.dim : c.live,
            ),
          for (final (i, x) in open.take(4).indexed)
            StaggerIn(
              key: ValueKey(x.id),
              index: i,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Container(
                      width: 3,
                      height: 22,
                      color: priorityColor(c, x.priority),
                    ),
                    const SizedBox(width: Sp.s2),
                    SizedBox(
                      width: 52,
                      child: HudText(
                        x.startMinute == null ? '--:--' : hhmm(x.startMinute!),
                        style: t.label,
                        color: c.live,
                      ),
                    ),
                    Expanded(
                      child: HudText(
                        x.title,
                        style: t.body,
                        upper: false,
                        maxLines: 1,
                      ),
                    ),
                    HudText(
                      'P${x.priority}',
                      style: t.caption,
                      color: priorityColor(c, x.priority),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------- timer

class _TimerPanel extends ConsumerStatefulWidget {
  const _TimerPanel();
  @override
  ConsumerState<_TimerPanel> createState() => _TimerPanelState();
}

class _TimerPanelState extends ConsumerState<_TimerPanel> {
  Timer? _tick;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final s = ref.watch(timerControllerProvider);
    final cfg = pomodoroOf(AppSettingsScope.of(context));
    if (s.running) {
      _tick ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => mounted ? setState(() {}) : null,
      );
    } else {
      _tick?.cancel();
      _tick = null;
    }
    final now = ref.watch(clockProvider).nowUtcMs();
    final text = s.mode == TimerMode.pomodoro
        ? clockText(s.remainingMs(now, cfg))
        : stopwatchText(s.elapsedMs(now));
    final ctl = ref.read(timerControllerProvider.notifier);
    return HudPanel(
      title: S.dashTimer,
      lamp: s.running ? LampState.live : LampState.idle,
      action: _open(context, '/timer'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HudText(
            s.isIdle ? S.timerIdle : phaseLabel(s, cfg),
            style: t.label,
            color: s.running ? c.live : c.title,
          ),
          HudText(
            text,
            style: t.numberBig,
            color: s.running ? c.live : c.primary,
            glow: s.running ? GlowLevel.g3 : GlowLevel.g2,
          ),
          const SizedBox(height: Sp.s2),
          Wrap(
            spacing: Sp.s2,
            runSpacing: Sp.s2,
            children: [
              if (s.subjectId == null && !s.running)
                HudButton(
                  label: S.openTimer,
                  onPressed: () => context.go('/timer'),
                )
              else
                HudButton(
                  label: s.running ? S.pause : (s.isIdle ? S.start : S.resume),
                  onPressed: ctl.toggle,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ streak

class _StreakPanel extends ConsumerWidget {
  const _StreakPanel();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final s = ref.watch(overallStreaksProvider);
    return HudPanel(
      title: S.dashStreak,
      lamp: (s?.current ?? 0) > 0 ? LampState.live : LampState.idle,
      action: _open(context, '/stats'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ModelView(
                'flame',
                color: c.primaryHot,
                size: 56,
                interactive: false,
              ),
              const SizedBox(width: Sp.s3),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HudText(S.current, style: t.caption),
                  TickUp(
                    value: (s?.current ?? 0).toDouble(),
                    builder: (v) => HudText(
                      '${v.round()}',
                      style: t.numberBig,
                      color: c.live,
                    ),
                  ),
                ],
              ),
            ],
          ),
          HudText('${S.best}  ${s?.best ?? 0}', style: t.label, color: c.title),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------- week strip

class _WeekStrip extends ConsumerWidget {
  const _WeekStrip({required this.today});
  final LocalDate today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final habits = ref.watch(habitHistoriesProvider) ?? const [];
    final w0 = today.startOfWeek(ref.watch(weekStartProvider));
    return HudPanel(
      title:
          '${S.dashWeek} // ${[for (var i = 0; i < 7; i++) weekdayNames[w0.addDays(i).weekday - 1]].join(' ')}',
      child: Row(
        children: [
          for (var i = 0; i < 7; i++) ...[
            if (i > 0) const SizedBox(width: Sp.s2),
            Expanded(
              child: Builder(
                builder: (context) {
                  final d = w0.addDays(i);
                  final r = d.isAfter(today) ? null : dayRatio(habits, d);
                  final isToday = d == today;
                  return Column(
                    children: [
                      HudText(
                        weekdayNames[d.weekday - 1],
                        style: t.caption,
                        color: isToday ? c.live : null,
                      ),
                      const SizedBox(height: Sp.s1),
                      SegmentedBar(value: r ?? 0, segments: 4),
                      const SizedBox(height: 2),
                      HudText(
                        r == null ? '--' : '${(r * 100).round()}%',
                        style: t.caption,
                        color: r == 1 ? c.live : null,
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}
