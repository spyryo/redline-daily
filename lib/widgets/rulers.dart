import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';

/// Ruler ticks along the top and left edges of a main screen (spec 2.3):
/// a hairline every 8 px, longer every 40 px and longest every 200 px.
class EdgeRulers extends StatelessWidget {
  const EdgeRulers({super.key, required this.child});
  final Widget child;

  static const double thickness = 10;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    return CustomPaint(
      foregroundPainter: _RulerPainter(c.primary),
      child: Padding(
        padding: const EdgeInsets.only(top: thickness, left: thickness),
        child: child,
      ),
    );
  }
}

class _RulerPainter extends CustomPainter {
  _RulerPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..strokeWidth = Stroke.hairline;
    double len(int i) => i % 25 == 0 ? 9 : (i % 5 == 0 ? 6 : 3);
    double alpha(int i) => i % 5 == 0 ? 0.6 : 0.3;
    for (var i = 0; i * 8.0 < size.width; i++) {
      final x = i * 8.0 + 0.5;
      p.color = color.withValues(alpha: alpha(i));
      canvas.drawLine(Offset(x, 0), Offset(x, len(i)), p);
    }
    for (var i = 0; i * 8.0 < size.height; i++) {
      final y = i * 8.0 + 0.5;
      p.color = color.withValues(alpha: alpha(i));
      canvas.drawLine(Offset(0, y), Offset(len(i), y), p);
    }
  }

  @override
  bool shouldRepaint(_RulerPainter o) => o.color != color;
}

/// Thin amber divider with ruler-style ticks (spec 2.3).
class TickDivider extends StatelessWidget {
  const TickDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    return SizedBox(
      height: 6,
      width: double.infinity,
      child: CustomPaint(painter: _DividerPainter(c.primary)),
    );
  }
}

class _DividerPainter extends CustomPainter {
  _DividerPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..strokeWidth = Stroke.hairline
      ..color = color.withValues(alpha: 0.6);
    canvas.drawLine(const Offset(0, 0.5), Offset(size.width, 0.5), p);
    for (double x = 0; x < size.width; x += 16) {
      canvas.drawLine(Offset(x + 0.5, 0), Offset(x + 0.5, 4), p);
    }
  }

  @override
  bool shouldRepaint(_DividerPainter o) => o.color != color;
}
