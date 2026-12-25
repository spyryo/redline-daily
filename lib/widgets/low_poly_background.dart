import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';

/// Faceted triangle background (spec 17.2). Jittered grid (about one vertex
/// per 120 x 120 px) with a fixed seed per screen, so every screen has a
/// stable pattern between launches. Each grid cell is split into two
/// triangles along its shorter diagonal, which on a jittered grid gives the
/// same look as a Delaunay triangulation at a fraction of the cost.
///
/// Dark: hairline amber outlines at 6-10%, 8% of triangles filled at 4%,
/// slow vertex drift (max 6 px, 40 s cycle), soft corner lightening at 4%.
/// Light: 3-4 paper tones, no outlines, static.
class LowPolyBackground extends StatefulWidget {
  const LowPolyBackground({
    super.key,
    required this.seed,
    required this.animate,
  });

  final int seed;

  /// Drift on/off (off in light mode, reduced motion, background).
  final bool animate;

  @override
  State<LowPolyBackground> createState() => _LowPolyBackgroundState();
}

class _LowPolyBackgroundState extends State<LowPolyBackground>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((d) {
    // ~1 px/s: repaint at 10 fps is plenty for this drift speed.
    final t = d.inMilliseconds / 1000;
    if ((t - _t.value).abs() >= 0.1) _t.value = t;
  });
  final _t = ValueNotifier<double>(0);

  @override
  void initState() {
    super.initState();
    if (widget.animate) _ticker.start();
  }

  @override
  void didUpdateWidget(LowPolyBackground old) {
    super.didUpdateWidget(old);
    if (widget.animate && !_ticker.isActive) _ticker.start();
    if (!widget.animate && _ticker.isActive) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    // Clipped: the mesh starts one cell outside the edges and must not
    // paint over neighbouring chrome (the rail).
    return ClipRect(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _MeshPainter(
            seed: widget.seed,
            colors: c,
            time: _t,
            animate: widget.animate,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _MeshPainter extends CustomPainter {
  _MeshPainter({
    required this.seed,
    required this.colors,
    required this.time,
    required this.animate,
  }) : super(repaint: time);

  final int seed;
  final HudColors colors;
  final ValueNotifier<double> time;
  final bool animate;

  static const cell = 120.0;

  @override
  void paint(Canvas canvas, Size size) {
    final rng = math.Random(seed);
    final cols = (size.width / cell).ceil() + 2;
    final rows = (size.height / cell).ceil() + 2;
    final t = animate ? time.value : 0.0;
    final w = 2 * math.pi / 40; // 40 s cycle

    // Grid is generated for a fixed large extent so resizing does not
    // reshuffle the pattern near the origin.
    final pts = List.generate(rows, (r) {
      return List.generate(cols, (q) {
        final jx = (rng.nextDouble() - 0.5) * cell * 0.7;
        final jy = (rng.nextDouble() - 0.5) * cell * 0.7;
        final ph = rng.nextDouble() * 2 * math.pi;
        final dx = 6 * math.sin(w * t + ph);
        final dy = 6 * math.cos(w * t * 0.8 + ph);
        return Offset((q - 1) * cell + jx + dx, (r - 1) * cell + jy + dy);
      });
    });
    final fillPick = math.Random(seed * 31 + 7);

    final dark = colors.isDark;
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = Stroke.hairline;
    final fill = Paint();
    const paper = [
      Color(0xFFFFF3DC),
      Color(0xFFFFEDCB),
      Color(0xFFFFE6B9),
      Color(0xFFFFE0A8),
    ];

    void tri(Offset a, Offset b, Offset c) {
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(c.dx, c.dy)
        ..close();
      final r = fillPick.nextDouble();
      if (dark) {
        if (r < 0.08) {
          canvas.drawPath(
            path,
            fill..color = colors.primary.withValues(alpha: 0.04),
          );
        }
        outline.color = colors.primary.withValues(
          alpha: 0.06 + 0.04 * fillPick.nextDouble(),
        );
        canvas.drawPath(path, outline);
      } else {
        // Light from the top-left: tone by triangle centre position.
        final cy = (a.dy + b.dy + c.dy) / 3 / size.height;
        final cx = (a.dx + b.dx + c.dx) / 3 / size.width;
        final idx = ((cx + cy) * 1.5 + r * 1.2).floor().clamp(0, 3);
        canvas.drawPath(path, fill..color = paper[idx]);
      }
    }

    for (var r = 0; r < rows - 1; r++) {
      for (var q = 0; q < cols - 1; q++) {
        final a = pts[r][q], b = pts[r][q + 1];
        final c = pts[r + 1][q], d = pts[r + 1][q + 1];
        if ((a - d).distanceSquared < (b - c).distanceSquared) {
          tri(a, b, d);
          tri(a, d, c);
        } else {
          tri(a, b, c);
          tri(b, d, c);
        }
      }
    }

    if (dark) {
      // Soft radial lightening toward the top-left corner at 4%.
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = RadialGradient(
            center: Alignment.topLeft,
            radius: 1.2,
            colors: [
              colors.primary.withValues(alpha: 0.04),
              colors.primary.withValues(alpha: 0),
            ],
          ).createShader(Offset.zero & size),
      );
    }
  }

  @override
  bool shouldRepaint(_MeshPainter o) =>
      o.seed != seed || o.colors != colors || o.animate != animate;
}
