import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models.dart';
import '../../domain/dates.dart';
import '../../effects/motion_widgets.dart';
import '../../l10n/strings.dart';
import '../../render3d/model_view.dart';
import '../../theme/chamfer.dart';
import '../../theme/crt_settings.dart';
import '../../theme/glow.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/habit_glyphs.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/interactive.dart';
import '../../widgets/hud_icons.dart';
import '../../widgets/paint_utils.dart';
import 'habit_actions.dart';
import 'habit_providers.dart';
import 'habit_row.dart';

bool _reduced(BuildContext context) =>
    HudEffects.of(context).reducedMotion ||
    (MediaQuery.maybeDisableAnimationsOf(context) ?? false);

/// Big progress hero for TODAY: animated ring, done count and a spinning
/// flame that grows as the day fills up.
class TodayHero extends StatelessWidget {
  const TodayHero({
    super.key,
    required this.done,
    required this.total,
    this.title,
  });
  final int done, total;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final compact = HudTheme.of(context).compact;
    final p = total == 0 ? 0.0 : done / total;
    final clear = total > 0 && done == total;
    final ring = compact ? 104.0 : 128.0;
    final dur = _reduced(context) ? Duration.zero : Motion.slow;

    return Semantics(
      container: true,
      label: '${S.todayProgress} $done / $total',
      child: ExcludeSemantics(
        child: _hero(context, c, t, compact, p, clear, ring, dur),
      ),
    );
  }

  Widget _hero(
    BuildContext context,
    HudColors c,
    HudType t,
    bool compact,
    double p,
    bool clear,
    double ring,
    Duration dur,
  ) {
    return CompletionFlash(
      done: clear,
      color: c.live,
      child: CustomPaint(
        painter: ChamferFramePainter(
          fill: c.surface,
          frame: clear ? c.live : c.primary,
          frameWidth: Stroke.heavy,
          cut: Chamfer.l,
          corners: Corners.signature,
          glow: effectiveGlow(context, GlowLevel.g1),
        ),
        child: Padding(
        padding: const EdgeInsets.all(Sp.s4),
        child: Row(
          children: [
            RepaintBoundary(
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: p),
                duration: dur,
                curve: Curves.easeOutCubic,
                builder: (context, v, _) => SizedBox.square(
                  dimension: ring,
                  child: CustomPaint(
                    painter: _RingPainter(
                      value: v.clamp(0, 1),
                      track: c.primary.withValues(alpha: 0.18),
                      fill: clear ? c.live : c.primaryHot,
                      width: compact ? 12 : 14,
                    ),
                    child: Center(
                      child: HudText(
                        '${(v * 100).clamp(0, 100).round()}%',
                        style: t.h1,
                        color: clear ? c.live : c.title,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: Sp.s4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HudText(title ?? S.todayProgress, style: t.caption),
                  const SizedBox(height: Sp.s1),
                  TickUp(
                    value: done.toDouble(),
                    builder: (x) => HudText(
                      '${x.round()}/$total',
                      style: t.numberBig,
                      color: clear ? c.live : null,
                    ),
                  ),
                  const SizedBox(height: Sp.s1),
                  AnimatedSwitcher(
                    duration: Motion.normal,
                    transitionBuilder: (child, a) => ScaleTransition(
                      scale: CurvedAnimation(
                        parent: a,
                        curve: Curves.easeOutBack,
                      ),
                      child: FadeTransition(opacity: a, child: child),
                    ),
                    child: HudText(
                      clear ? S.allClear : '${total - done} ${S.leftToday}',
                      key: ValueKey(clear),
                      style: t.label,
                      color: clear ? c.live : c.primaryHot,
                    ),
                  ),
                ],
              ),
            ),
            if (!compact || MediaQuery.sizeOf(context).width > 400)
              AnimatedScale(
                scale: 0.7 + 0.4 * p,
                duration: dur,
                curve: Curves.easeOutCubic,
                child: RepaintBoundary(
                  child: ModelView(
                    clear ? 'trophy' : 'flame',
                    key: ValueKey(clear),
                    color: clear ? c.live : c.primaryHot,
                    size: compact ? 72 : 96,
                    interactive: false,
                  ),
                ),
              ),
          ],
        ),
      ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.value,
    required this.track,
    required this.fill,
    required this.width,
  });
  final double value, width;
  final Color track, fill;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(width / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = track;
    canvas.drawArc(r, 0, math.pi * 2, false, base);
    if (value <= 0) return;
    // Segmented arc: 24 chunky blocks, HUD style.
    const n = 24;
    const gap = 0.05;
    final seg = math.pi * 2 / n;
    final lit = (value * n).ceil();
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = fill;
    for (var i = 0; i < lit; i++) {
      final sweep = i == lit - 1 ? seg * (value * n - i) - gap : seg - gap;
      if (sweep <= 0) continue;
      canvas.drawArc(r, -math.pi / 2 + i * seg, sweep, false, p);
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) =>
      o.value != value || o.fill != fill || o.track != track;
}

/// Seven-day strip (HabitNow style): weekday, date and a mini completion
/// ring per day; tapping any day switches the active day view.
class WeekStrip extends StatelessWidget {
  const WeekStrip({
    super.key,
    required this.views,
    required this.today,
    this.selected,
    this.onSelect,
  });
  final List<HabitView> views;
  final LocalDate today;
  final LocalDate? selected;
  final ValueChanged<LocalDate>? onSelect;

  static const _days = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

  double _rate(LocalDate d) {
    var due = 0, done = 0;
    for (final v in views) {
      if (!v.dueOn(d)) continue;
      due++;
      if (v.doneOn(d)) done++;
    }
    return due == 0 ? -1 : done / due;
  }

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final active = selected ?? today;
    return Row(
      children: [
        for (var i = -3; i <= 3; i++)
          Expanded(
            child: StaggerIn(
              index: i + 3,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Builder(
                  builder: (context) {
                    final d = today.addDays(i);
                    final isToday = i == 0;
                    final isSel = d == active;
                    final future = i > 0;
                    final r = future ? -1.0 : _rate(d);
                    final fg = isSel ? c.onFill : (isToday ? c.live : c.primary);
                    final tile = CustomPaint(
                      painter: ChamferFramePainter(
                        fill: isSel ? c.primaryHot : c.surface,
                        frame: isSel
                            ? c.primaryHot
                            : (isToday ? c.live : c.primary.withValues(alpha: 0.45)),
                        frameWidth: isSel || isToday ? Stroke.heavy : Stroke.normal,
                        cut: Chamfer.s,
                        corners: Corners.signature,
                      ),
                      child: ExcludeSemantics(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: Sp.s2),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              HudText(
                                _days[d.weekday - 1],
                                style: t.caption,
                                color: isSel ? c.onFill : c.dim,
                              ),
                              HudText(
                                '${d.day}',
                                style: t.h2,
                                color: fg,
                                glow: GlowLevel.none,
                              ),
                              const SizedBox(height: 2),
                              SizedBox.square(
                                dimension: 14,
                                child: CustomPaint(
                                  painter: _RingPainter(
                                    value: r < 0 ? 0 : r,
                                    track: fg.withValues(alpha: 0.25),
                                    fill: r >= 1
                                        ? (isSel ? c.onFill : c.live)
                                        : fg,
                                    width: 3.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                    if (onSelect == null) return tile;
                    return Interactive(
                      onTap: () => onSelect!(d),
                      semanticLabel: d.key,
                      toggled: isSel,
                      corners: Corners.signature,
                      cut: Chamfer.s,
                      builder: (_, _) => tile,
                    );
                  },
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// A chunky habit card for TODAY: filled glyph tile, bold name, streak,
/// swipe-right-to-complete (for check habits), and a big control.
class HabitCard extends ConsumerWidget {
  const HabitCard({
    super.key,
    required this.view,
    required this.onOpen,
    this.date,
    this.editable = true,
    this.selected = false,
  });
  final HabitView view;
  final VoidCallback onOpen;
  final LocalDate? date;
  final bool editable;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final h = view.habit;
    final d = date ?? view.today;
    final accent = accentColor(c, h.accent);
    final done = view.doneOn(d);
    final s = view.streak;
    final goal = switch (h.goalType) {
      GoalType.check => view.rule.label,
      GoalType.count => '${h.goalTarget} ${S.fieldPerDay}',
      GoalType.timed => S.minutesShort(h.goalTarget),
    };
    final reduced = _reduced(context);

    Widget card = CustomPaint(
      painter: ChamferFramePainter(
        fill: done
            ? c.live.withValues(alpha: 0.12)
            : selected
            ? c.primary.withValues(alpha: 0.12)
            : c.surface,
        frame: done ? c.live : (selected ? c.primaryHot : c.primary),
        frameWidth: selected ? Stroke.heavy : Stroke.normal,
        cut: Chamfer.m,
        corners: Corners.signature,
      ),
      child: Padding(
        padding: const EdgeInsets.all(Sp.s3),
        child: Row(
          children: [
            Expanded(
              child: Interactive(
                onTap: onOpen,
                semanticLabel: '${h.name} details',
                corners: Corners.signature,
                builder: (context, st) => AnimatedScale(
                  scale: st.pressed && !reduced ? 0.98 : 1,
                  duration: Motion.micro,
                  child: Row(
                    children: [
                      AnimatedContainer(
                        duration: Motion.normal,
                        width: 52,
                        height: 52,
                        decoration: ShapeDecoration(
                          color: done ? c.live : accent,
                          shape: const ChamferedBorder(cut: Chamfer.s),
                        ),
                        alignment: Alignment.center,
                        child: GlyphIcon(
                          habitGlyph(h.icon),
                          color: c.onFill,
                          size: 28,
                        ),
                      ),
                      const SizedBox(width: Sp.s3),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AnimatedDefaultTextStyle(
                              duration: Motion.fast,
                              style: t.h2.style.copyWith(
                                color: done ? c.live : c.title,
                                decoration: done
                                    ? TextDecoration.lineThrough
                                    : TextDecoration.none,
                                decorationThickness: 2.5,
                              ),
                              child: Text(
                                h.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(height: Sp.s1),
                            Wrap(
                              spacing: Sp.s3,
                              runSpacing: Sp.s1,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                HudText(goal, style: t.caption),
                                StreakBadge(count: s.current, unit: s.unit),
                              ],
                            ),
                            if (h.goalType != GoalType.check) ...[
                              const SizedBox(height: Sp.s2),
                              SegmentedBar(
                                value: view.progressOn(d).clamp(0, 1),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (editable) ...[
              const SizedBox(width: Sp.s2),
              _Pop(
                trigger: done,
                child: HabitControl(view: view, date: d),
              ),
            ],
          ],
        ),
      ),
    );

    if (editable && h.goalType == GoalType.check) {
      card = GestureDetector(
        onHorizontalDragEnd: (details) {
          final vx = details.primaryVelocity ?? 0;
          if (vx > 240 && !done) {
            setHabitValue(
              context,
              ref,
              h,
              d,
              1,
              wasDone: done,
              today: view.today,
            );
          } else if (vx < -240 && done) {
            setHabitValue(
              context,
              ref,
              h,
              d,
              0,
              wasDone: done,
              today: view.today,
            );
          }
        },
        child: card,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: Sp.s3),
      child: CompletionFlash(
        done: done,
        color: c.live,
        child: card,
      ),
    );
  }
}

/// Elastic pop when [trigger] turns true.
class _Pop extends StatefulWidget {
  const _Pop({required this.trigger, required this.child});
  final bool trigger;
  final Widget child;

  @override
  State<_Pop> createState() => _PopState();
}

class _PopState extends State<_Pop> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: 1,
  );

  @override
  void didUpdateWidget(_Pop old) {
    super.didUpdateWidget(old);
    if (widget.trigger && !old.trigger && !_reduced(context)) {
      _a.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _a,
    builder: (context, child) {
      final v = _a.value;
      final s = v >= 1 ? 1.0 : 1 + 0.35 * math.sin(v * math.pi) * (1 - v);
      return Transform.scale(scale: s, child: child);
    },
    child: widget.child,
  );
}
