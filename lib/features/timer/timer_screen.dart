import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/settings.dart';
import '../../data/models.dart';
import '../../domain/planner_logic.dart' show hhmm;
import '../../domain/repeat_rule.dart' show weekdayNames;
import '../../domain/report.dart' show hoursText;
import '../../domain/timer_engine.dart';
import '../../l10n/strings.dart';
import '../../theme/chamfer.dart';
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
import '../../widgets/paint_utils.dart';
import '../habits/habit_actions.dart' show accentColor;
import '../habits/habit_providers.dart' show todayProvider, weekStartProvider;
import '../habits/habit_row.dart' show MiniStepper;
import '../planner/planner_providers.dart' show subjectsProvider;
import '../stats/stats_providers.dart' show yearSessionsProvider;
import 'countdown_view.dart';
import 'timer_controller.dart';
import 'label_sheet.dart';
import 'timer_widgets.dart';

enum TimerTab { pomodoro, stopwatch, countdown }

/// 05 TIMER: a ring, one big button that asks for a label, and this week's
/// hours.
class TimerScreen extends ConsumerStatefulWidget {
  const TimerScreen({super.key});

  @override
  ConsumerState<TimerScreen> createState() => _TimerScreenState();
}

class _TimerScreenState extends ConsumerState<TimerScreen> {
  late TimerTab _tab =
      ref.read(timerControllerProvider).mode == TimerMode.stopwatch
      ? TimerTab.stopwatch
      : TimerTab.pomodoro;

  bool _textFocused() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    return ctx != null &&
        ctx.findAncestorStateOfType<EditableTextState>() != null;
  }

  Future<void> _setTab(TimerTab tab) async {
    if (tab == _tab) return;
    final ctl = ref.read(timerControllerProvider.notifier);
    final s = ref.read(timerControllerProvider);
    if (tab != TimerTab.countdown) {
      final mode = tab == TimerTab.stopwatch
          ? TimerMode.stopwatch
          : TimerMode.pomodoro;
      if (mode != s.mode && !s.isIdle) {
        final ok = await _confirmSwitch();
        if (!ok) return;
      }
      ctl.setMode(mode);
    }
    setState(() => _tab = tab);
  }

  Future<bool> _confirmSwitch() async {
    final t = HudType.of(context);
    final r = await showHudDialog<bool>(
      context: context,
      title: S.switchModeTitle,
      body: HudText(S.switchModeBody, style: t.body),
      actions: [
        Builder(
          builder: (ctx) => HudButton.secondary(
            label: S.cancel,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
        ),
        Builder(
          builder: (ctx) => HudButton.danger(
            label: S.switchMode,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ),
      ],
    );
    return r == true;
  }

  @override
  Widget build(BuildContext context) {
    final compact = HudTheme.of(context).compact;
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    final pad = compact ? Sp.s3 : Sp.s5;

    final tabs = HudSegmented<TimerTab>(
      options: const {
        TimerTab.pomodoro: S.modePomodoro,
        TimerTab.stopwatch: S.modeStopwatch,
        TimerTab.countdown: S.modeCountdown,
      },
      selected: _tab,
      onChanged: _setTab,
    );

    final Widget content;
    if (_tab == TimerTab.countdown) {
      content = const CountdownView();
    } else {
      const main = _TimerMain();
      const side = _WeekPanel();
      content = wide
          ? const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: SingleChildScrollView(child: main)),
                SizedBox(width: Sp.s4),
                Expanded(flex: 4, child: SingleChildScrollView(child: side)),
              ],
            )
          : ListView(
              key: const PageStorageKey('timer'),
              padding: EdgeInsets.only(bottom: bottomInset(context)),
              children: const [
                main,
                SizedBox(height: Sp.s3),
                side,
              ],
            );
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): () {
          if (_tab != TimerTab.countdown && !_textFocused()) {
            startFocusFlow(context, ref);
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: Padding(
          padding: EdgeInsets.fromLTRB(pad, pad, pad, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(child: tabs),
              ),
              const SizedBox(height: Sp.s3),
              Expanded(child: content),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ring, digits and one big button. Everything else shows only when it can
/// be used.
class _TimerMain extends ConsumerWidget {
  const _TimerMain();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(timerControllerProvider);
    final ctl = ref.read(timerControllerProvider.notifier);
    final settings = AppSettingsScope.of(context);
    final t = HudType.of(context);
    final pomodoro = s.mode == TimerMode.pomodoro;
    final secondary = <Widget>[
      if (s.isIdle && pomodoro)
        HudButton.secondary(
          label: S.setup,
          onPressed: () => _openSetup(context),
        ),
      if (!s.isIdle && pomodoro)
        HudButton.secondary(label: S.skip, onPressed: ctl.skip),
      if (!s.isIdle && !pomodoro) ...[
        HudButton(
          label: S.stopSave,
          onPressed: () async {
            final overlay = Overlay.of(context).context;
            final ok = await ctl.stopAndSave();
            // A saved run gets the full celebration (FocusWatcher).
            if (!ok && overlay.mounted) {
              showHudToast(overlay, S.sessionTooShort, error: true);
            }
          },
        ),
        if (s.running) HudButton.secondary(label: S.lap, onPressed: ctl.lap),
      ],
      if (!s.isIdle) HudButton.secondary(label: S.reset, onPressed: ctl.reset),
    ];

    return HudPanel.hero(
      title: pomodoro ? S.modePomodoro : S.modeStopwatch,
      lamp: s.running ? LampState.live : LampState.idle,
      child: Column(
        children: [
          const TimerRing(),
          const SizedBox(height: Sp.s5),
          _BigButton(
            label: s.running ? S.pause : (s.isIdle ? S.start : S.resume),
            running: s.running,
            onTap: () => startFocusFlow(context, ref),
          ),
          const SizedBox(height: Sp.s4),
          if (pomodoro && s.isIdle) ...[
            Wrap(
              alignment: WrapAlignment.center,
              spacing: Sp.s2,
              runSpacing: Sp.s2,
              children: [
                for (final m in const [15, 25, 45, 60])
                  HudChip(
                    label: '${m}M',
                    selected: settings.focusMin == m,
                    onTap: () => settings.focusMin = m,
                  ),
              ],
            ),
            const SizedBox(height: Sp.s3),
          ],
          Wrap(
            alignment: WrapAlignment.center,
            spacing: Sp.s3,
            runSpacing: Sp.s2,
            children: secondary,
          ),
          if (!pomodoro && s.laps.isNotEmpty) ...[
            const SizedBox(height: Sp.s3),
            for (final (i, l) in s.laps.indexed.toList().reversed.take(5))
              HudText(
                '${S.lap} ${(i + 1).toString().padLeft(2, '0')}   ${stopwatchText(l)}',
                style: t.caption,
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _openSetup(BuildContext context) => showHudDialog<void>(
    context: context,
    title: S.timerSettings,
    body: const _PomodoroSetup(),
    actions: [
      Builder(
        builder: (ctx) =>
            HudButton(label: S.save, onPressed: () => Navigator.of(ctx).pop()),
      ),
    ],
  );
}

/// The one obvious action: wide, tall, bright.
class _BigButton extends StatelessWidget {
  const _BigButton({
    required this.label,
    required this.running,
    required this.onTap,
  });
  final String label;
  final bool running;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    return Interactive(
      onTap: onTap,
      semanticLabel: label,
      builder: (context, s) {
        final base = running ? c.live : c.primaryHot;
        return AnimatedScale(
          scale: s.pressed ? 0.97 : 1,
          duration: Motion.micro,
          child: CustomPaint(
            painter: ChamferFramePainter(
              fill: running
                  ? base.withValues(alpha: s.hovered ? 0.22 : 0.14)
                  : base,
              frame: base,
              frameWidth: Stroke.heavy,
              cut: Chamfer.m,
              corners: Corners.signature,
              glow: effectiveGlow(
                context,
                s.hovered ? GlowLevel.g3 : GlowLevel.g2,
              ),
            ),
            child: SizedBox(
              width: 260,
              height: 64,
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    HudIcon(
                      running ? HudIconData.pause : HudIconData.play,
                      color: running ? c.live : c.onFill,
                      size: 20,
                    ),
                    const SizedBox(width: Sp.s3),
                    HudText(
                      label,
                      style: t.h2,
                      color: running ? c.live : c.onFill,
                      glow: GlowLevel.none,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PomodoroSetup extends StatelessWidget {
  const _PomodoroSetup();

  @override
  Widget build(BuildContext context) {
    final s = AppSettingsScope.of(context);
    final t = HudType.of(context);
    Widget row(String label, Widget control) => Padding(
      padding: const EdgeInsets.symmetric(vertical: Sp.s2),
      child: Row(
        children: [
          Expanded(child: HudText(label, style: t.label)),
          control,
        ],
      ),
    );
    String two(int v) => v.toString().padLeft(2, '0');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        row(
          S.focusMin,
          MiniStepper(
            value: s.focusMin,
            target: 180,
            step: 5,
            label: S.focusMin,
            format: two,
            onChanged: (v) => s.focusMin = v,
          ),
        ),
        row(
          S.shortMin,
          MiniStepper(
            value: s.shortMin,
            target: 60,
            label: S.shortMin,
            format: two,
            onChanged: (v) => s.shortMin = v,
          ),
        ),
        row(
          S.longMin,
          MiniStepper(
            value: s.longMin,
            target: 120,
            step: 5,
            label: S.longMin,
            format: two,
            onChanged: (v) => s.longMin = v,
          ),
        ),
        row(
          S.cycles,
          MiniStepper(
            value: s.cyclesBeforeLong,
            target: 12,
            label: S.cycles,
            format: two,
            onChanged: (v) => s.cyclesBeforeLong = v,
          ),
        ),
        row(
          S.autoAdvance,
          HudToggle(
            value: s.autoAdvance,
            semanticLabel: S.autoAdvance,
            onChanged: (v) => s.autoAdvance = v,
          ),
        ),
        row(
          S.weeklyTarget,
          MiniStepper(
            value: s.weeklyStudyMin,
            target: 10080,
            step: 30,
            label: S.weeklyTarget,
            format: (v) => '$v',
            onChanged: (v) => s.weeklyStudyMin = v,
          ),
        ),
      ],
    );
  }
}

/// Hours focused this week, day by day, and the latest sessions.
class _WeekPanel extends ConsumerStatefulWidget {
  const _WeekPanel();
  @override
  ConsumerState<_WeekPanel> createState() => _WeekPanelState();
}

class _WeekPanelState extends ConsumerState<_WeekPanel> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final today = ref.watch(todayProvider).value;
    if (today == null) return const HudLoading(text: S.loading);
    final w0 = today.startOfWeek(ref.watch(weekStartProvider));
    final week = [
      for (final s
          in ref.watch(yearSessionsProvider).value ?? const <StudySession>[])
        if (!s.date.isBefore(w0)) s,
    ]..sort((a, b) => b.startUtc.compareTo(a.startUtc));
    final subjects = {
      for (final s in ref.watch(subjectsProvider).value ?? const <Subject>[])
        s.id: s,
    };
    final perDay = List.filled(7, 0);
    for (final s in week) {
      final i = s.date.daysSince(w0);
      if (i < 7) perDay[i] += s.accumulatedMs;
    }
    final total = perDay.fold<int>(0, (a, b) => a + b);
    final targetMs = AppSettingsScope.of(context).weeklyStudyMin * 60000;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HudPanel(
          title: S.focusWeek,
          lamp: total > 0 ? LampState.live : LampState.idle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HudText(hoursText(total), style: t.numberBig, color: c.live),
              const SizedBox(height: Sp.s1),
              HudText(S.ofTarget(hoursText(targetMs)), style: t.caption),
              const SizedBox(height: Sp.s2),
              SmoothBar(value: targetMs == 0 ? 0 : total / targetMs),
              const SizedBox(height: Sp.s4),
              DayBars(
                values: [for (final ms in perDay) ms / 60000],
                labels: [
                  for (var i = 0; i < 7; i++)
                    weekdayNames[w0.addDays(i).weekday - 1],
                ],
                highlight: today.daysSince(w0),
                format: (m) => m <= 0
                    ? '0'
                    : m < 60
                    ? '${m.round()}M'
                    : '${(m / 60).toStringAsFixed(1)}H',
              ),
            ],
          ),
        ),
        const SizedBox(height: Sp.s3),
        HudPanel(
          title: S.focusLog,
          staggerIndex: 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (week.isEmpty) HudText(S.noFocusYet, style: t.caption),
              for (final s in _all ? week : week.take(4))
                _SessionRow(
                  key: ValueKey(s.id),
                  session: s,
                  subject: subjects[s.subjectId],
                  showDate: s.date != today,
                ),
              if (week.length > 4) ...[
                const SizedBox(height: Sp.s3),
                Center(
                  child: HudChip(
                    label: _all ? S.showLess : '${S.showAll} ${week.length}',
                    onTap: () => setState(() => _all = !_all),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SessionRow extends ConsumerWidget {
  const _SessionRow({
    super.key,
    required this.session,
    required this.subject,
    required this.showDate,
  });
  final StudySession session;
  final Subject? subject;
  final bool showDate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final start = DateTime.fromMillisecondsSinceEpoch(
      session.startUtc,
      isUtc: true,
    ).toLocal();
    final col = subject == null ? c.dim : accentColor(c, subject!.accent);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: Sp.s2),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: c.primary.withValues(alpha: 0.2),
            width: Stroke.hairline,
          ),
        ),
      ),
      child: Row(
        children: [
          Container(width: 3, height: 28, color: col),
          const SizedBox(width: Sp.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HudText(
                  subject?.name ?? '--',
                  style: t.label,
                  color: col,
                  maxLines: 1,
                ),
                HudText(
                  '${showDate ? '${session.date.key.substring(5)}  ' : ''}${hhmm(start.hour * 60 + start.minute)}  ${session.mode == StudyMode.pomodoro ? S.modePomodoro : S.modeStopwatch}',
                  style: t.caption,
                ),
              ],
            ),
          ),
          HudText(
            stopwatchText(session.accumulatedMs),
            style: t.label,
            color: c.live,
          ),
        ],
      ),
    );
  }
}
