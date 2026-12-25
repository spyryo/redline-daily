import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';

/// The app's mark: a flat rising graph, the same shape as the app icon
/// (tool/generate_app_icon.py). With [grow] the bars rise into place.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, required this.size, this.grow = false});
  final double size;
  final bool grow;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    Widget paint(double v) => CustomPaint(
      size: Size.square(size),
      painter: _MarkPainter(v, c.primaryHot, c.live, c.primary),
    );
    if (!grow) return paint(1);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 900),
      builder: (_, v, _) => paint(v),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.t, this.bar, this.last, this.line);
  final double t;
  final Color bar, last, line;

  static const _bars = [(18.0, 60.0), (35.0, 50.0), (52.0, 38.0), (69.0, 26.0)];
  static const _line = [
    Offset(24.5, 47),
    Offset(41.5, 36),
    Offset(58.5, 25),
    Offset(75.5, 12),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    // The mark spans 18..82 by 8..82 of its grid: fill the box with it.
    final k = size.width / 76;
    canvas.scale(k);
    canvas.translate(-12, -7);
    final p = Paint();
    for (final (i, (x, top)) in _bars.indexed) {
      final v = Curves.easeOutCubic.transform(
        ((t - i * 0.12) / 0.45).clamp(0.0, 1.0),
      );
      if (v == 0) continue;
      canvas.drawRRect(
        RRect.fromLTRBR(
          x,
          82 - (82 - top) * v,
          x + 13,
          82,
          const Radius.circular(3),
        ),
        p..color = i == 3 ? last : bar,
      );
    }
    // Below about 20 px the line would only blur the bars.
    final v = ((t - 0.55) / 0.45).clamp(0.0, 1.0);
    if (size.width < 20 || v == 0) return;
    final path = Path()..addPolygon(_line, false);
    final m = path.computeMetrics().first;
    canvas.drawPath(
      m.extractPath(0, m.length * v),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = line,
    );
    canvas.drawCircle(_line.first, 4.2, p..color = line);
    if (v == 1) canvas.drawCircle(_line.last, 4.2, p);
  }

  @override
  bool shouldRepaint(_MarkPainter o) =>
      o.t != t || o.bar != bar || o.last != last || o.line != line;
}
