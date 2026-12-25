import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui' show PointMode;

import 'package:flutter/widgets.dart';

import '../theme/chamfer.dart';
import '../theme/glow.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

/// Strokes [path] with an optional glow pass beneath it (used by painters,
/// where wrapping in a [Glow] widget would nest).
void strokeGlow(
  Canvas canvas,
  Path path,
  Color color,
  double width,
  GlowLevel glow,
) {
  if (glow != GlowLevel.none) {
    final (sigma, alpha) = kGlowSpec[glow]!;
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width + 1
        ..color = color.withValues(alpha: alpha)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma),
    );
  }
  canvas.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeJoin = StrokeJoin.miter
      ..color = color,
  );
}

/// 1 px dots on an 8 px grid. Spec 15.3. Drawn in code, never an image.
void paintDots(Canvas canvas, Size size, Color color) {
  final paint = Paint()..color = color;
  final pts = <Offset>[];
  for (double y = 4; y < size.height; y += 8) {
    for (double x = 4; x < size.width; x += 8) {
      pts.add(Offset(x, y));
    }
  }
  canvas.drawRawPoints(
    PointMode.points,
    Float32List.fromList([
      for (final p in pts) ...[p.dx, p.dy],
    ]),
    paint..strokeWidth = 1,
  );
}

/// Chamfered fill + dot texture + frame.
class ChamferFramePainter extends CustomPainter {
  ChamferFramePainter({
    required this.fill,
    required this.frame,
    required this.frameWidth,
    required this.cut,
    required this.corners,
    this.dots,
    this.glow = GlowLevel.none,
    this.progress = 1,
  });

  final Color fill;
  final Color frame;
  final double frameWidth;
  final double cut;
  final Corners corners;
  final Color? dots;
  final GlowLevel glow;

  /// 0..1: how much of the outline is drawn (panel open animation).
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final path = chamferPath(r.deflate(frameWidth / 2), cut, corners);
    if (ShapeMode.glass) {
      _paintGlass(canvas, path, r);
      return;
    }
    canvas.drawPath(path, Paint()..color = fill);
    if (dots != null) {
      canvas.save();
      canvas.clipPath(path);
      paintDots(canvas, size, dots!);
      canvas.restore();
    }
    var outline = path;
    if (progress < 1) {
      outline = Path();
      for (final m in path.computeMetrics()) {
        outline.addPath(m.extractPath(0, m.length * progress), Offset.zero);
      }
    }
    strokeGlow(canvas, outline, frame, frameWidth, glow);
  }

  /// Frosted glass: translucent fill brighter at the top, a gloss sheen on
  /// the upper part, a thin bright inner edge and a soft outer line. No
  /// blur: the backdrop photo is already soft, and skipping BackdropFilter
  /// keeps scrolling at 60 fps on phones.
  void _paintGlass(Canvas canvas, Path path, Rect r) {
    final clear = fill.a < 0.02;
    if (!clear) {
      canvas.drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter, [
            fill.withValues(alpha: (fill.a * 1.5).clamp(0, 1)),
            fill.withValues(alpha: fill.a * 0.7),
          ]),
      );
      canvas.save();
      canvas.clipPath(path);
      final sheen = Rect.fromLTWH(r.left, r.top, r.width, r.height * 0.45);
      canvas.drawRect(
        sheen,
        Paint()
          ..shader = ui.Gradient.linear(sheen.topCenter, sheen.bottomCenter, [
            const Color(0x2EFFFFFF),
            const Color(0x00FFFFFF),
          ]),
      );
      canvas.restore();
    }
    final a = progress.clamp(0.0, 1.0);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = frameWidth.clamp(1.0, 1.5)
        ..color = frame.withValues(alpha: frame.a * 0.7 * a),
    );
    if (!clear) {
      canvas.drawPath(
        path.shift(const Offset(0, 1)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Color.fromRGBO(255, 255, 255, 0.22 * a),
      );
    }
  }

  @override
  bool shouldRepaint(ChamferFramePainter o) =>
      o.fill != fill ||
      o.frame != frame ||
      o.frameWidth != frameWidth ||
      o.cut != cut ||
      o.corners != corners ||
      o.dots != dots ||
      o.glow != glow ||
      o.progress != progress;
}

/// Keyboard focus ring: 2.5 px `title` chamfered outline offset by 3 px.
/// Spec 15.6.
class FocusRing extends StatelessWidget {
  const FocusRing({
    super.key,
    required this.visible,
    required this.cut,
    required this.corners,
    required this.child,
  });

  final bool visible;
  final double cut;
  final Corners corners;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!visible) return child;
    final c = HudColors.of(context);
    return CustomPaint(
      foregroundPainter: _RingPainter(c.title, cut, corners),
      child: child,
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.color, this.cut, this.corners);
  final Color color;
  final double cut;
  final Corners corners;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).inflate(3);
    canvas.drawPath(
      chamferPath(r, cut + 2, corners),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = Stroke.heavy
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.color != color;
}

/// Diamond status lamp (8 px square rotated 45 degrees). Spec 15.3.
class StatusLamp extends StatelessWidget {
  const StatusLamp({super.key, required this.color, this.size = 8});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final glow = effectiveGlow(context, GlowLevel.g1);
    return CustomPaint(
      size: Size.square(size * 1.42),
      painter: _LampPainter(color, glow),
    );
  }
}

class _LampPainter extends CustomPainter {
  _LampPainter(this.color, this.glow);
  final Color color;
  final GlowLevel glow;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2, cy = size.height / 2, h = size.width / 2;
    final p = Path()
      ..moveTo(cx, cy - h)
      ..lineTo(cx + h, cy)
      ..lineTo(cx, cy + h)
      ..lineTo(cx - h, cy)
      ..close();
    if (glow != GlowLevel.none) {
      final (sigma, alpha) = kGlowSpec[glow]!;
      canvas.drawPath(
        p,
        Paint()
          ..color = color.withValues(alpha: alpha)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma),
      );
    }
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_LampPainter o) => o.color != color || o.glow != glow;
}
