import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../theme/glow.dart';
import '../../theme/typography.dart';

/// Circular progress made of 60 short radial ticks (spec 16.6). While running,
/// the leading tick sparks, a subtle radial beam orbits, and the inner octagon
/// breathes with a soft ambient glow.
class SegmentRing extends StatelessWidget {
  const SegmentRing({
    super.key,
    required this.progress,
    required this.color,
    required this.off,
    required this.flicker,
    required this.child,
    this.size = 300,
    this.running = false,
    this.pulse = 0.0,
  });

  final double progress;
  final Color color, off;

  /// 0..1 phase of the leading-tick flicker (or 0 when still).
  final double flicker;
  final Widget child;
  final double size;
  final bool running;

  /// Continuous 0..1 animation phase while running (drives orbit & breath).
  final double pulse;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _RingPainter(
        progress,
        color,
        off,
        flicker,
        effectiveGlow(context, GlowLevel.g2),
        running,
        pulse,
      ),
      child: Center(child: child),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(
    this.p,
    this.color,
    this.off,
    this.flicker,
    this.glow,
    this.running,
    this.pulse,
  );
  final double p, flicker, pulse;
  final Color color, off;
  final GlowLevel glow;
  final bool running;

  @override
  void paint(Canvas canvas, Size size) {
    const n = 60;
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final filled = (p * n).floor();
    final breath = running ? (0.5 + 0.5 * math.sin(pulse * math.pi * 2)) : 0.0;

    // Subtle orbiting scanner trail while timer is running.
    if (running) {
      final sweepAngle = -math.pi / 2 + pulse * math.pi * 2;
      final scanRect = Rect.fromCircle(center: c, radius: r - 12);
      canvas.drawArc(
        scanRect,
        sweepAngle - 0.55,
        0.55,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 14
          ..color = color.withValues(alpha: 0.08 + 0.06 * breath)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
    }

    final on = Paint()
      ..color = color
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.butt;
    final halo = glow == GlowLevel.none
        ? null
        : (Paint()
            ..color = color.withValues(
              alpha: (kGlowSpec[glow]!.$2 + (running ? 0.08 * breath : 0))
                  .clamp(0.0, 1.0),
            )
            ..strokeWidth = 6
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              kGlowSpec[glow]!.$1,
            ));
    final dim = Paint()
      ..color = off
      ..strokeWidth = 2;
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + i * 2 * math.pi / n;
      final dir = Offset(math.cos(a), math.sin(a));
      final major = i % 5 == 0;
      final inner = r - (major ? 22 : 16);
      final isLead = i == filled && p > 0 && p < 1;
      final outer = r - (isLead && running ? 1 : 4);
      final p1 = c + dir * inner, p2 = c + dir * outer;
      if (i < filled) {
        if (halo != null) canvas.drawLine(p1, p2, halo);
        canvas.drawLine(p1, p2, on);
      } else if (isLead) {
        if (halo != null && running) {
          canvas.drawLine(p1, p2, halo);
        }
        canvas.drawLine(
          p1,
          p2,
          Paint()
            ..color = color.withValues(alpha: 0.4 + 0.6 * flicker)
            ..strokeWidth = running ? 5 : 4,
        );
      } else {
        canvas.drawLine(p1, p2, dim);
      }
    }
    // Faceted inner ring (an octagon: circles are polygons, spec 17.1).
    final ir = r - 34 + (running ? breath * 2.0 : 0.0);
    final path = Path();
    final rotOffset = running ? pulse * (math.pi / 4) : 0.0;
    for (var i = 0; i <= 8; i++) {
      final a = -math.pi / 2 + i * math.pi / 4 + math.pi / 8 + rotOffset;
      final pt = c + Offset(math.cos(a), math.sin(a)) * ir;
      i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    if (running) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = color.withValues(alpha: 0.14 + 0.14 * breath)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = running ? 1.5 : 1
        ..color = running ? color.withValues(alpha: 0.35 + 0.25 * breath) : off,
    );
  }

  @override
  bool shouldRepaint(_RingPainter o) =>
      o.p != p ||
      o.color != color ||
      o.flicker != flicker ||
      o.glow != glow ||
      o.running != running ||
      o.pulse != pulse;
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
