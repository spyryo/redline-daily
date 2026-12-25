import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/settings.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/timer_engine.dart';
import '../../l10n/strings.dart';
import '../../theme/crt_settings.dart';
import '../../theme/glow.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../planner/planner_providers.dart' show subjectsProvider;
import 'timer_controller.dart';

/// The live ring with its digits. Only the ring's own layer repaints while
/// it runs; the digits rebuild four times a second.
class TimerRing extends ConsumerStatefulWidget {
  const TimerRing({super.key, this.size});
  final double? size;

  @override
  ConsumerState<TimerRing> createState() => _TimerRingState();
}

class _TimerRingState extends ConsumerState<TimerRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  );
  Timer? _tick;

  void _sync(bool running, bool reduced) {
    if (running) {
      _tick ??= Timer.periodic(
        const Duration(milliseconds: 250),
        (_) => mounted ? setState(() {}) : null,
      );
    } else {
      _tick?.cancel();
      _tick = null;
    }
    final breathe = running && !reduced;
    if (breathe && !_breath.isAnimating) _breath.repeat(reverse: true);
    if (!breathe && _breath.isAnimating) {
      _breath.stop();
      _breath.value = 0;
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(timerControllerProvider);
    final cfg = pomodoroOf(AppSettingsScope.of(context));
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final compact = HudTheme.of(context).compact;
    _sync(s.running, HudEffects.of(context).reducedMotion);
    final now = ref.watch(clockProvider).nowUtcMs();
    final pomodoro = s.mode == TimerMode.pomodoro;
    final isBreak = pomodoro && s.phase != Phase.focus;
    final accent = isBreak ? c.info : c.live;
    final size = widget.size ?? (compact ? 260.0 : 320.0);
    final label = (ref.watch(subjectsProvider).value ?? const <Subject>[])
        .where((x) => x.id == s.subjectId)
        .firstOrNull
        ?.name;
    final small = size < 200;
    return SegmentRing(
      size: size,
      progress: s.progress(now, cfg),
      color: accent,
      off: c.dim.withValues(alpha: 0.35),
      breath: _breath,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: size * 0.16),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              HudText(
                isBreak || s.isIdle || label == null
                    ? phaseLabel(s, cfg)
                    : (label.length > 16
                          ? '${label.substring(0, 15)}..'
                          : label),
                style: small ? t.caption : t.label,
                color: isBreak ? c.info : c.title,
              ),
              const SizedBox(height: Sp.s1),
              HudText(
                pomodoro
                    ? clockText(s.remainingMs(now, cfg))
                    : stopwatchText(s.elapsedMs(now)),
                style: HudTextStyle(bigDigits(t, compact), GlowLevel.none),
                color: s.running ? accent : c.primary,
              ),
              const SizedBox(height: Sp.s2),
              if (pomodoro)
                RoundDots(
                  total: cfg.cyclesBeforeLong,
                  done: s.phase == Phase.focus ? s.cycle - 1 : s.cycle,
                  color: c.live,
                  off: c.dim,
                )
              else if (s.laps.isNotEmpty)
                HudText(S.laps(s.laps.length), style: t.caption),
            ],
          ),
        ),
      ),
    );
  }
}

/// Round progress ring. While running it breathes softly.
class SegmentRing extends StatelessWidget {
  const SegmentRing({
    super.key,
    required this.progress,
    required this.color,
    required this.off,
    required this.child,
    this.breath = const AlwaysStoppedAnimation(0),
    this.size = 300,
  });

  final double progress;
  final Color color, off;
  final Animation<double> breath;
  final Widget child;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: progress),
            duration: const Duration(milliseconds: 300),
            builder: (_, p, _) =>
                CustomPaint(painter: _RingPainter(p, color, off, breath)),
          ),
        ),
        Center(child: child),
      ],
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.p, this.color, this.off, this.breath)
    : super(repaint: breath);
  final double p;
  final Color color, off;
  final Animation<double> breath;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final w = size.width * 0.045;
    final r = size.width / 2 - w * 1.4;
    final b = Curves.easeInOut.transform(breath.value);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w;
    canvas.drawCircle(c, r, line..color = off);
    if (p <= 0) return;
    final rect = Rect.fromCircle(center: c, radius: r);
    final sweep = math.pi * 2 * p.clamp(0.0, 1.0);
    // A wide faint pass stands in for glow without a blur filter.
    canvas.drawArc(
      rect,
      -math.pi / 2,
      sweep,
      false,
      line
        ..strokeWidth = w * (1.8 + 0.8 * b)
        ..color = color.withValues(alpha: 0.10 + 0.10 * b),
    );
    canvas.drawArc(
      rect,
      -math.pi / 2,
      sweep,
      false,
      line
        ..strokeWidth = w
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter o) =>
      o.p != p || o.color != color || o.off != off;
}

/// Pomodoro round markers: filled diamonds for finished rounds with pop scale.
class RoundDots extends StatelessWidget {
  const RoundDots({
    super.key,
    required this.total,
    required this.done,
    required this.color,
    required this.off,
  });
  final int total, done;
  final Color color, off;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < total; i++)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: AnimatedScale(
            scale: i < done ? 1.15 : 1.0,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutBack,
            child: CustomPaint(
              size: const Size.square(12),
              painter: _Diamond(i < done ? color : off, i < done),
            ),
          ),
        ),
    ],
  );
}

class _Diamond extends CustomPainter {
  _Diamond(this.color, this.fill);
  final Color color;
  final bool fill;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Path()
      ..moveTo(s.width / 2, 0)
      ..lineTo(s.width, s.height / 2)
      ..lineTo(s.width / 2, s.height)
      ..lineTo(0, s.height / 2)
      ..close();
    canvas.drawPath(
      p,
      Paint()
        ..color = color
        ..style = fill ? PaintingStyle.fill : PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_Diamond o) => o.color != color || o.fill != fill;
}

/// Very large timer digits (96 desktop / 64 phone), monospaced so they never
/// jump width.
TextStyle bigDigits(HudType t, bool compact) =>
    t.numberBig.style.copyWith(fontSize: compact ? 60 : 92, letterSpacing: 2);
