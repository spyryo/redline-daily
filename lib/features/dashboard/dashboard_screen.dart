import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/settings.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/dates.dart';
import '../../domain/progression.dart';
import '../../domain/rank.dart';
import '../../domain/repeat_rule.dart' show weekdayNames;
import '../../domain/report.dart' show hoursText;
import '../../domain/stats.dart';
import '../../domain/timer_engine.dart';
import '../../effects/motion_widgets.dart';
import '../../effects/rank_slam.dart' show rankColor;
import '../../l10n/strings.dart';
import '../../render3d/model_view.dart';
import '../../theme/glow.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_dialog.dart';
import '../../widgets/hud_icons.dart';
import '../../widgets/hud_panel.dart';
import '../../widgets/interactive.dart';
import '../../widgets/smooth_charts.dart';
import '../attendance/attendance_screen.dart'
    show allAttendanceProvider, statusColor, statusLabel;
import '../body/check_in.dart';
import '../habits/habit_providers.dart';
import '../habits/habit_row.dart';
import '../stats/stats_providers.dart';
import '../timer/label_sheet.dart';
import '../timer/timer_controller.dart';

/// 01 DASH: rank, today, focus and the week. Everything else is one tap
/// away on its own screen.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final compact = HudTheme.of(context).compact;
    final gap = compact ? Sp.s3 : Sp.s4;
    final today = ref.watch(todayProvider).value;
    if (today == null) return const Center(child: HudLoading(text: S.loading));

    final rank = _RankPanel(today: today);
    final strip = CheckInStrip(today: today);
    const habits = _TodayPanel();
    final focus = _FocusPanel(today: today);
    final week = _WeekPanel(today: today);

    Widget row(int a, Widget left, int b, Widget right) => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: a, child: left),
          SizedBox(width: gap),
          Expanded(flex: b, child: right),
        ],
      ),
    );
    final rows = compact
        ? [rank, strip, habits, focus, week]
        : [row(5, rank, 6, habits), strip, row(4, focus, 7, week)];
    return ListView(
      key: const PageStorageKey('dash'),
      padding: EdgeInsets.all(
        compact ? Sp.s3 : Sp.s5,
      ).copyWith(bottom: bottomInset(context)),
      children: [
        for (final (i, r) in rows.indexed) ...[
          if (i > 0) SizedBox(height: gap),
          r,
        ],
      ],
    );
  }
}

Widget _open(BuildContext context, String path, String label) => Interactive(
  onTap: () => context.go(path),
  semanticLabel: 'OPEN $label',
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

class _RankPanel extends ConsumerWidget {
  const _RankPanel({required this.today});
  final LocalDate today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final score = ref.watch(styleScoreProvider);
    return HudPanel.hero(
      title: S.rank,
      action: _open(context, '/stats', S.navStats),
      child: score == null
          ? const HudLoading(text: S.loading)
          : RankCard(score: score, today: today),
    );
  }
}

/// The player card: emblem, rank, level with XP, the way to the next rank
/// and a remark that changes daily.
class RankCard extends ConsumerWidget {
  const RankCard({super.key, required this.score, required this.today});
  final StyleScore score;
  final LocalDate today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final compact = HudTheme.of(context).compact;
    final lvl = ref.watch(levelProvider);
    final col = rankColor(c, score.rank);
    Widget bar(String left, String right, double v, Color color) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: HudText(left, style: t.label, maxLines: 1)),
            const SizedBox(width: Sp.s2),
            HudText(right, style: t.caption),
          ],
        ),
        const SizedBox(height: Sp.s1),
        SmoothBar(value: v, color: color),
      ],
    );
    final bars = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        bar(
          S.level(lvl.level),
          S.xpOf(lvl.into, lvl.need),
          lvl.progress,
          c.live,
        ),
        const SizedBox(height: Sp.s3),
        bar(
          '${S.score} ${score.display}',
          score.rank.next == null
              ? S.maxRank
              : '${score.rank.next!.label} AT ${score.rank.next!.minScore}',
          score.toNext,
          col,
        ),
      ],
    );
    final remark = HudText(
      rankRemark(score.rank, today),
      style: t.label,
      color: c.text,
      textAlign: TextAlign.center,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            SlamIn(
              child: ModelView(
                'rank_${score.rank.name}',
                color: col,
                size: compact ? 76 : 104,
                // Still until dragged: a spinning model redraws the whole
                // screen thirty times a second.
                spin: false,
                semanticLabel: '${S.rank} ${score.rank.label}',
              ),
            ),
            const SizedBox(width: Sp.s3),
            SlamIn(
              delay: const Duration(milliseconds: 80),
              child: HudText(
                score.rank.label,
                style: HudTextStyle(
                  t.display.style.copyWith(
                    fontSize: compact ? 52 : 72,
                    height: 1,
                  ),
                  GlowLevel.g3,
                ),
                color: col,
              ),
            ),
            const SizedBox(width: Sp.s4),
            // Phones have no room for bars beside the emblem.
            Expanded(child: compact ? remark : bars),
          ],
        ),
        const SizedBox(height: Sp.s4),
        if (compact) bars else remark,
      ],
    );
  }
}

// ------------------------------------------------------------------- today

class _TodayPanel extends ConsumerWidget {
  const _TodayPanel();

  static const _shown = 4;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final views = ref.watch(habitViewsProvider).value ?? const <HabitView>[];
    final due = views.where((v) => v.dueToday).toList()
      ..sort((a, b) => (a.doneToday ? 1 : 0) - (b.doneToday ? 1 : 0));
    final done = due.where((v) => v.doneToday).length;
    final all = due.isNotEmpty && done == due.length;
    return HudPanel(
      title: S.dashToday,
      lamp: all ? LampState.live : LampState.idle,
      staggerIndex: 1,
      action: _open(context, '/habits', S.navHabits),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              HudText(
                '$done/${due.length}',
                style: t.h1,
                color: all ? c.live : c.primary,
              ),
              const SizedBox(width: Sp.s3),
              Expanded(
                child: SmoothBar(
                  value: due.isEmpty ? 0 : done / due.length,
                  color: all ? c.live : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: Sp.s2),
          if (views.isEmpty)
            Center(
              child: HudButton(
                label: S.newHabit,
                onPressed: () => context.go('/habits'),
              ),
            )
          else if (due.isEmpty)
            HudText(S.noneDue, style: t.caption)
          else if (all)
            HudText(
              S.allClear,
              style: t.label,
              color: c.live,
              textAlign: TextAlign.center,
            ),
          for (final v in due.take(_shown))
            HabitRow(
              key: ValueKey(v.id),
              view: v,
              onOpen: () => context.go('/habits'),
            ),
          if (due.length > _shown) ...[
            const SizedBox(height: Sp.s3),
            Center(
              child: HudChip(
                label: '+${due.length - _shown}',
                onTap: () => context.go('/habits'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------- focus

class _FocusPanel extends ConsumerStatefulWidget {
  const _FocusPanel({required this.today});
  final LocalDate today;
  @override
  ConsumerState<_FocusPanel> createState() => _FocusPanelState();
}

class _FocusPanelState extends ConsumerState<_FocusPanel> {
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
    if (s.running) {
      _tick ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => mounted ? setState(() {}) : null,
      );
    } else {
      _tick?.cancel();
      _tick = null;
    }
    final cfg = pomodoroOf(AppSettingsScope.of(context));
    final per = ref.watch(focusPerDayProvider);
    final w0 = widget.today.startOfWeek(ref.watch(weekStartProvider));
    var week = 0;
    for (var i = 0; i < 7; i++) {
      week += per[w0.addDays(i)] ?? 0;
    }
    final now = ref.watch(clockProvider).nowUtcMs();
    Widget stat(String label, String value, Color color) => Expanded(
      child: Column(
        children: [
          HudText(label, style: t.caption),
          const SizedBox(height: Sp.s1),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: HudText(value, style: t.h1, color: color),
          ),
        ],
      ),
    );
    return HudPanel(
      title: S.dashFocus,
      lamp: s.running ? LampState.live : LampState.idle,
      staggerIndex: 2,
      action: _open(context, '/timer', S.navTimer),
      child: Column(
        children: [
          if (s.isIdle)
            Row(
              children: [
                stat(S.focusToday, hoursText(per[widget.today] ?? 0), c.live),
                const SizedBox(width: Sp.s3),
                stat(S.thisWeek, hoursText(week), c.primary),
              ],
            )
          else ...[
            HudText(phaseLabel(s, cfg), style: t.caption),
            const SizedBox(height: Sp.s1),
            HudText(
              s.mode == TimerMode.pomodoro
                  ? clockText(s.remainingMs(now, cfg))
                  : stopwatchText(s.elapsedMs(now)),
              style: t.numberBig,
              color: s.running ? c.live : c.primary,
            ),
          ],
          const SizedBox(height: Sp.s4),
          HudButton(
            label: s.running
                ? S.pause
                : (s.isIdle ? S.startFocusLong : S.resume),
            icon: HudIcon(
              s.running ? HudIconData.pause : HudIconData.play,
              color: c.onFill,
              size: 14,
            ),
            onPressed: () => startFocusFlow(context, ref),
          ),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------------- week

class _WeekPanel extends ConsumerWidget {
  const _WeekPanel({required this.today});
  final LocalDate today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final habits = ref.watch(habitHistoriesProvider) ?? const [];
    final attendance = {
      for (final a
          in ref.watch(allAttendanceProvider).value ?? const <AttendanceDay>[])
        a.date: a.status,
    };
    final w0 = today.startOfWeek(ref.watch(weekStartProvider));
    return HudPanel(
      title: S.dashWeekTitle,
      staggerIndex: 3,
      action: _open(context, '/attendance', S.navAttend),
      child: Row(
        children: [
          for (var i = 0; i < 7; i++) ...[
            if (i > 0) const SizedBox(width: Sp.s1),
            Expanded(
              child: _DayBox(
                day: w0.addDays(i),
                today: today,
                percent: w0.addDays(i).isAfter(today)
                    ? 0
                    : ((dayRatio(habits, w0.addDays(i)) ?? 0) * 100).round(),
                status: attendance[w0.addDays(i)],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One day: its name, how much got done (0 when nothing did) and a small
/// attendance box. Tap to mark attendance.
class _DayBox extends ConsumerWidget {
  const _DayBox({
    required this.day,
    required this.today,
    required this.percent,
    required this.status,
  });
  final LocalDate day, today;
  final int percent;
  final AttendanceStatus? status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final isToday = day == today, future = day.isAfter(today);
    final mark = status == null ? null : statusColor(c, status!);
    BoxDecoration box(Color fill, Color line) => BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(c.glass || c.soft ? 8 : 0),
      border: Border.all(color: line, width: isToday ? 2 : 1),
    );
    return Interactive(
      onTap: future ? null : () => pickAttendance(context, ref, day, status),
      semanticLabel:
          '${weekdayNames[day.weekday - 1]}, $percent%, '
          '${S.attendanceFor} ${status == null ? '-' : statusLabel(status!)}',
      builder: (context, s) => Opacity(
        opacity: future ? 0.5 : 1,
        child: Column(
          children: [
            HudText(
              weekdayNames[day.weekday - 1],
              style: t.caption,
              color: isToday ? c.live : null,
              maxLines: 1,
            ),
            const SizedBox(height: Sp.s1),
            AnimatedContainer(
              duration: Motion.normal,
              height: 48,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 2),
              decoration: box(
                c.live.withValues(alpha: 0.45 * percent / 100),
                isToday ? c.live : c.primary.withValues(alpha: 0.35),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: HudText(
                  '$percent',
                  style: t.h2,
                  color: percent == 0 ? c.dim : c.text,
                ),
              ),
            ),
            const SizedBox(height: Sp.s1),
            AnimatedContainer(
              duration: Motion.normal,
              height: 28,
              alignment: Alignment.center,
              decoration: box(
                mark ?? c.bg.withValues(alpha: 0),
                mark ?? c.primary.withValues(alpha: s.hovered ? 0.8 : 0.35),
              ),
              child: HudText(
                status == null ? '-' : statusLabel(status!).substring(0, 1),
                style: t.label,
                color: mark == null ? c.dim : c.onFill,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks for a day's attendance and stores it.
Future<void> pickAttendance(
  BuildContext context,
  WidgetRef ref,
  LocalDate day,
  AttendanceStatus? current,
) async {
  final picked = await showHudDialog<String>(
    context: context,
    title: '${S.attendanceFor} ${weekdayNames[day.weekday - 1]} ${day.day}',
    body: Builder(
      builder: (ctx) => Wrap(
        spacing: Sp.s2,
        runSpacing: Sp.s2,
        children: [
          for (final s in AttendanceStatus.values)
            HudChip(
              label: statusLabel(s),
              selected: s == current,
              onTap: () => Navigator.of(ctx).pop(s.name),
            ),
          if (current != null)
            HudChip(label: S.clearDay, onTap: () => Navigator.of(ctx).pop('')),
        ],
      ),
    ),
    actions: const [],
  );
  if (picked == null) return;
  final repo = ref.read(attendanceRepositoryProvider);
  if (picked.isEmpty) {
    await repo.clear(day);
  } else {
    await repo.setStatus(day, AttendanceStatus.values.byName(picked));
  }
}
