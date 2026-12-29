import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../audio/sound_service.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/dates.dart';
import '../../l10n/strings.dart';
import '../../theme/glow.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/habit_glyphs.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_icons.dart';
import '../../widgets/interactive.dart';
import '../../theme/chamfer.dart';
import '../../effects/motion_widgets.dart';
import 'habit_actions.dart';
import 'habit_providers.dart';

/// One habit in a list (spec 15.6 list row / 16.3): accent marker bar,
/// glyph, name, the goal control and the streak badge.
class HabitRow extends ConsumerWidget {
  const HabitRow({
    super.key,
    required this.view,
    this.onOpen,
    this.showControl = true,
    this.selected = false,
  });

  final HabitView view;
  final VoidCallback? onOpen;
  final bool showControl;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final compact = HudTheme.of(context).compact;
    final h = view.habit;
    final accent = accentColor(c, h.accent);
    final done = view.doneToday;
    final s = view.streak;
    final goal = switch (h.goalType) {
      GoalType.check => '',
      GoalType.count => ' // ${h.goalTarget} ${S.fieldPerDay}',
      GoalType.timed => ' // ${S.minutesShort(h.goalTarget)}',
    };

    return CompletionFlash(
      done: done,
      color: c.live,
      child: AnimatedOpacity(
        duration: Motion.fast,
        opacity: showControl && done ? 0.55 : 1,
        child: Interactive(
          onTap: onOpen,
          semanticLabel: h.name,
          corners: const Corners(),
          builder: (context, st) => Container(
            constraints: BoxConstraints(minHeight: compact ? 56 : 48),
            decoration: BoxDecoration(
              color: selected
                  ? c.primary.withValues(alpha: 0.12)
                  : st.hovered
                  ? c.primary.withValues(alpha: 0.08)
                  : c.surface.withValues(alpha: 0),
              border: Border(
                bottom: BorderSide(
                  color: c.primary.withValues(alpha: 0.25),
                  width: Stroke.hairline,
                ),
              ),
            ),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(width: 3, color: accent),
                  const SizedBox(width: Sp.s3),
                  Center(
                    child: GlyphIcon(
                      habitGlyph(h.icon),
                      color: accent,
                      size: 22,
                      glow: GlowLevel.g1,
                    ),
                  ),
                  const SizedBox(width: Sp.s3),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: Sp.s2),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          HudText(
                            h.name,
                            style: t.body,
                            upper: false,
                            maxLines: 2,
                            color: done && showControl ? c.live : null,
                          ),
                          const SizedBox(height: 2),
                          Wrap(
                            spacing: Sp.s3,
                            children: [
                              HudText(
                                '${view.rule.label}$goal',
                                style: t.caption,
                              ),
                              if (h.endDate case final end? when !showControl)
                                HudText(
                                  view.today.isAfter(end)
                                      ? S.endedOn(end.key)
                                      : S.endsOn(end.key),
                                  style: t.caption,
                                ),
                              StreakBadge(count: s.current, unit: s.unit),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (showControl) ...[
                    const SizedBox(width: Sp.s2),
                    Center(child: HabitControl(view: view)),
                  ],
                  const SizedBox(width: Sp.s2),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The goal control for [date] (defaults to today): check box, count stepper
/// or timed logger.
class HabitControl extends ConsumerWidget {
  const HabitControl({super.key, required this.view, this.date});
  final HabitView view;
  final LocalDate? date;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final h = view.habit;
    final d = date ?? view.today;
    final val = view.valueOn(d);
    final done = view.doneOn(d);
    Future<void> set(int v) => setHabitValue(
      context,
      ref,
      h,
      d,
      v,
      wasDone: done,
      today: view.today,
    );
    return switch (h.goalType) {
      GoalType.check => HudCheckbox(
        value: done,
        semanticLabel: h.name,
        onChanged: (v) => set(v ? 1 : 0),
      ),
      GoalType.count => MiniStepper(
        value: val,
        target: h.goalTarget,
        label: h.name,
        onChanged: set,
      ),
      GoalType.timed => TimedControl(view: view, date: d, onSet: set),
    };
  }
}

/// Compact `[-] 03/05 [+]` for list rows.
class MiniStepper extends StatelessWidget {
  const MiniStepper({
    super.key,
    required this.value,
    required this.target,
    required this.label,
    required this.onChanged,
    this.step = 1,
    this.format,
  });

  final int value, target, step;
  final String label;
  final ValueChanged<int> onChanged;
  final String Function(int)? format;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    String two(int v) => v.toString().padLeft(2, '0');
    final met = value >= target;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _MiniBtn(
          icon: '-',
          label: '$label -',
          onTap: value > 0
              ? () {
                  SoundScope.of(context).play(Sfx.countInc, rate: 0.85);
                  onChanged((value - step).clamp(0, 1 << 30));
                }
              : null,
        ),
        const SizedBox(width: Sp.s1),
        TickUp(
          value: value.toDouble(),
          builder: (v) => HudText(
            format?.call(v.round()) ?? '${two(v.round())}/${two(target)}',
            style: t.label,
            color: met ? c.live : c.primary,
            glow: met ? GlowLevel.g2 : GlowLevel.g1,
          ),
        ),
        const SizedBox(width: Sp.s1),
        _MiniBtn(
          icon: '+',
          label: '$label +',
          onTap: () {
            SoundScope.of(context).play(
              Sfx.countInc,
              rate: 1 + 0.06 * (value / step + 1).clamp(0, 12),
            );
            onChanged(value + step);
          },
        ),
      ],
    );
  }
}

class _MiniBtn extends StatelessWidget {
  const _MiniBtn({required this.icon, required this.label, this.onTap});
  final String icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final size = HudTheme.of(context).compact ? 44.0 : 32.0;
    return Interactive(
      onTap: onTap,
      semanticLabel: label,
      builder: (context, s) {
        final col = !s.enabled
            ? c.dim
            : (s.hovered || s.pressed ? c.primaryHot : c.primary);
        return SizedBox.square(
          dimension: size,
          child: Center(
            child: Container(
              width: 26,
              height: 26,
              decoration: ShapeDecoration(
                color: s.pressed ? col.withValues(alpha: 0.25) : null,
                shape: ChamferedBorder(
                  cut: Chamfer.s,
                  side: BorderSide(color: col, width: Stroke.normal),
                ),
              ),
              alignment: Alignment.center,
              child: HudText(icon, style: t.label, color: col),
            ),
          ),
        );
      },
    );
  }
}

/// Timed goal: minutes logged / target, +5 minutes, and a start/stop timer.
class TimedControl extends ConsumerStatefulWidget {
  const TimedControl({
    super.key,
    required this.view,
    required this.date,
    required this.onSet,
  });
  final HabitView view;
  final LocalDate date;
  final Future<void> Function(int seconds) onSet;

  @override
  ConsumerState<TimedControl> createState() => _TimedControlState();
}

class _TimedControlState extends ConsumerState<TimedControl> {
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
    final v = widget.view;
    final d = widget.date;
    final isToday = d == v.today;
    final baseVal = v.valueOn(d);
    final clock = ref.watch(clockProvider);
    final startedAt = isToday ? ref.watch(habitTimersProvider)[v.id] : null;
    final running = startedAt != null;
    if (running && _tick == null) {
      _tick = Timer.periodic(
        const Duration(seconds: 1),
        (_) => mounted ? setState(() {}) : null,
      );
    } else if (!running) {
      _tick?.cancel();
      _tick = null;
    }
    final live = running ? ((clock.nowUtcMs() - startedAt) / 1000).floor() : 0;
    final secs = baseVal + live;
    String mmss(int s) =>
        '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
    final met = secs >= v.habit.goalTarget * 60;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        HudText(
          '${mmss(secs)}/${v.habit.goalTarget}M',
          style: t.label,
          color: running || met ? c.live : c.primary,
          glow: running ? GlowLevel.g2 : GlowLevel.g1,
        ),
        const SizedBox(width: Sp.s1),
        _TimerBtn(
          icon: HudIconData.add,
          label: S.plus5,
          onTap: () => widget.onSet(baseVal + 300),
        ),
        if (isToday)
          _TimerBtn(
            icon: running ? HudIconData.stop : HudIconData.play,
            label: running ? S.stopTimer : S.startTimer,
            hot: running,
            onTap: () {
              final timers = ref.read(habitTimersProvider.notifier);
              if (running) {
                final add = timers.stop(v.id, clock.nowUtcMs());
                widget.onSet(baseVal + add);
              } else {
                SoundScope.of(context).play(Sfx.sessionStart);
                timers.start(v.id, clock.nowUtcMs());
              }
            },
          ),
      ],
    );
  }
}

class _TimerBtn extends StatelessWidget {
  const _TimerBtn({
    required this.icon,
    required this.label,
    required this.onTap,
    this.hot = false,
  });
  final HudIconData icon;
  final String label;
  final VoidCallback onTap;
  final bool hot;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final size = HudTheme.of(context).compact ? 44.0 : 32.0;
    return Interactive(
      onTap: onTap,
      semanticLabel: label,
      builder: (context, s) => SizedBox.square(
        dimension: size,
        child: Center(
          child: HudIcon(
            icon,
            size: 16,
            color: hot ? c.live : (s.hovered ? c.primaryHot : c.primary),
            glow: hot ? GlowLevel.g2 : GlowLevel.none,
          ),
        ),
      ),
    );
  }
}
