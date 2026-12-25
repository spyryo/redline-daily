import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../theme/crt_settings.dart';
import '../theme/motion.dart';
import '../theme/tokens.dart';

bool _reduced(BuildContext context) =>
    HudEffects.of(context).reducedMotion ||
    (MediaQuery.maybeDisableAnimationsOf(context) ?? false);

/// List item entrance (spec 15.7): rises 10 px and fades
/// in, staggered per index; only the first 5 are staggered.
class StaggerIn extends StatefulWidget {
  const StaggerIn({super.key, required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  State<StaggerIn> createState() => _StaggerInState();
}

class _StaggerInState extends State<StaggerIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(
    vsync: this,
    duration: Motion.normal,
  );
  Timer? _delay;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (_reduced(context)) {
      _a.value = 1;
      return;
    }
    final i = widget.index.clamp(0, 4);
    if (i == 0) {
      _a.forward();
    } else {
      _delay = Timer(Duration(milliseconds: 35 * i), () {
        if (mounted) _a.forward();
      });
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _a,
    child: widget.child,
    builder: (context, child) {
      final v = Motion.fastCurve.transform(_a.value);
      if (v >= 1) return child!;
      return Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, 10 * (1 - v)),
          child: child,
        ),
      );
    },
  );
}

/// When [done] turns true, a bright band sweeps across the child and its
/// edge flashes in [color] (glow3 completion flash, spec 5 / 15.6).
class CompletionFlash extends StatefulWidget {
  const CompletionFlash({
    super.key,
    required this.done,
    required this.color,
    required this.child,
  });
  final bool done;
  final Color color;
  final Widget child;

  @override
  State<CompletionFlash> createState() => _CompletionFlashState();
}

class _CompletionFlashState extends State<CompletionFlash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 480),
  );

  @override
  void didUpdateWidget(CompletionFlash old) {
    super.didUpdateWidget(old);
    if (widget.done && !old.done && !_reduced(context)) _a.forward(from: 0);
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _a,
    child: widget.child,
    builder: (context, child) {
      if (!_a.isAnimating) return child!;
      final v = _a.value;
      final pop = 1.0 + 0.022 * math.sin(v * math.pi) * (1 - v * 0.4);
      return Transform.scale(
        scale: pop,
        child: CustomPaint(
          foregroundPainter: _FlashPainter(widget.color, v),
          child: child,
        ),
      );
    },
  );
}

class _FlashPainter extends CustomPainter {
  _FlashPainter(this.color, this.t);
  final Color color;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    // Sweep band, fast then slowing.
    final x = Curves.easeOutCubic.transform(t) * (size.width + 140) - 70;
    final fade = (1 - t).clamp(0.0, 1.0);
    canvas.drawRect(
      r,
      Paint()
        ..shader = LinearGradient(
          colors: [
            color.withValues(alpha: 0),
            color.withValues(alpha: 0.38 * fade),
            color.withValues(alpha: 0),
          ],
          stops: const [0, 0.5, 1],
        ).createShader(Rect.fromLTWH(x - 70, 0, 140, size.height)),
    );
    // Edge flash.
    canvas.drawRect(
      r.deflate(1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = Stroke.heavy
        ..color = color.withValues(alpha: 0.9 * fade)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 12 * fade + 0.1),
    );
    // Crisp spark burst near the completion side.
    final origin = Offset(size.width * 0.85, size.height * 0.5);
    final spread = Curves.easeOutCubic.transform(t) * 34;
    final sparkPaint = Paint()
      ..color = color.withValues(alpha: 0.95 * fade)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.square;
    for (var i = 0; i < 8; i++) {
      final angle = i * (math.pi * 2 / 8) + 0.35;
      final dir = Offset(math.cos(angle), math.sin(angle));
      final p1 = origin + dir * (spread * 0.45);
      final p2 = origin + dir * (spread + 4 * fade);
      canvas.drawLine(p1, p2, sparkPaint);
    }
  }

  @override
  bool shouldRepaint(_FlashPainter o) => o.t != t || o.color != color;
}

/// Slow breathing for live status lamps (idle motion, spec 15.7).
class Pulse extends StatefulWidget {
  const Pulse({super.key, required this.enabled, required this.child});
  final bool enabled;
  final Widget child;

  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  void _sync() {
    final run = widget.enabled && !_reduced(context);
    if (run && !_a.isAnimating) _a.repeat(reverse: true);
    if (!run && _a.isAnimating) {
      _a.stop();
      _a.value = 1;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(Pulse old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: Tween(
      begin: 0.45,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _a, curve: Curves.easeInOut)),
    child: widget.child,
  );
}

/// One-time entrance for hero values (rank letter, emblem): drops in from
/// 1.5x with a small overshoot after [delay]. Reduced motion shows it at
/// once.
class SlamIn extends StatefulWidget {
  const SlamIn({super.key, required this.child, this.delay = Duration.zero});
  final Widget child;
  final Duration delay;

  @override
  State<SlamIn> createState() => _SlamInState();
}

class _SlamInState extends State<SlamIn> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: Motion.slam);
  Timer? _t;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (_reduced(context)) {
      _a.value = 1;
      return;
    }
    if (widget.delay == Duration.zero) {
      _a.forward();
    } else {
      _t = Timer(widget.delay, () {
        if (mounted) _a.forward();
      });
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _a,
    child: widget.child,
    builder: (context, child) {
      final v = _a.value;
      if (v >= 1) return child!;
      final scale = 1.22 - 0.22 * Curves.easeOutBack.transform(v);
      return Opacity(
        opacity: Curves.easeOut.transform(v.clamp(0, 1)),
        child: Transform.scale(scale: scale, child: child),
      );
    },
  );
}

/// Sweeps a single bright scan bar down over its child once, when first
/// shown. Used on hero panels so they "power on". No-op with reduced motion.
class SweepOnce extends StatefulWidget {
  const SweepOnce({super.key, required this.child});
  final Widget child;

  @override
  State<SweepOnce> createState() => _SweepOnceState();
}

class _SweepOnceState extends State<SweepOnce>
    with SingleTickerProviderStateMixin {
  late final _a = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!_reduced(context) && !HudColors.of(context).soft) _a.forward();
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    return CustomPaint(
      foregroundPainter: _SweepPainter(_a, c.primaryHot),
      child: widget.child,
    );
  }
}

class _SweepPainter extends CustomPainter {
  _SweepPainter(this.t, this.color) : super(repaint: t);
  final Animation<double> t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final v = t.value;
    if (v <= 0 || v >= 1) return;
    final y = Curves.easeInOut.transform(v) * size.height;
    canvas.drawRect(
      Rect.fromLTWH(0, y - 24, size.width, 24),
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, y - 24), Offset(0, y), [
          color.withValues(alpha: 0),
          color.withValues(alpha: 0.14),
        ]),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, y, size.width, 1.5),
      Paint()..color = color.withValues(alpha: 0.7 * (1 - v * 0.5)),
    );
  }

  @override
  bool shouldRepaint(_SweepPainter old) => old.color != color;
}
