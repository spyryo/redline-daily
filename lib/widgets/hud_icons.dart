import 'package:flutter/widgets.dart';

import '../theme/glow.dart';
import '../theme/typography.dart';
import 'paint_utils.dart';

/// Angular polyline icons drawn in code on a 24-unit grid (spec 17.3).
/// Stage 2 ships the navigation set; the rest arrive with their features.
enum HudIconData {
  dash,
  habits,
  plan,
  attend,
  timer,
  stats,
  config,
  more,
  add,
  close,
  chevronLeft,
  chevronRight,
  collapse,
  expand,
  skull,
  flame,
  edit,
  delete,
  archive,
  restore,
  calendar,
  play,
  pause,
  widget,
  stop,
  check,
  warning,
}

/// Each icon: a list of polylines (open) in 24x24 units. A polyline whose
/// first and last points match is closed.
const Map<HudIconData, List<List<Offset>>> _shapes = {
  HudIconData.dash: [
    [Offset(3, 3), Offset(10, 3), Offset(10, 12), Offset(3, 12), Offset(3, 3)],
    [Offset(14, 3), Offset(21, 3), Offset(21, 8), Offset(14, 8), Offset(14, 3)],
    [
      Offset(14, 12),
      Offset(21, 12),
      Offset(21, 21),
      Offset(14, 21),
      Offset(14, 12),
    ],
    [
      Offset(3, 16),
      Offset(10, 16),
      Offset(10, 21),
      Offset(3, 21),
      Offset(3, 16),
    ],
  ],
  HudIconData.habits: [
    [Offset(4, 3), Offset(20, 3), Offset(20, 21), Offset(4, 21), Offset(4, 3)],
    [Offset(7, 12), Offset(10.5, 15.5), Offset(17, 8)],
  ],
  HudIconData.plan: [
    [Offset(3, 5), Offset(21, 5), Offset(21, 21), Offset(3, 21), Offset(3, 5)],
    [Offset(3, 10), Offset(21, 10)],
    [Offset(8, 2), Offset(8, 7)],
    [Offset(16, 2), Offset(16, 7)],
    [Offset(7, 14), Offset(11, 14)],
    [Offset(7, 17), Offset(15, 17)],
  ],
  HudIconData.attend: [
    [Offset(12, 3), Offset(16, 7), Offset(12, 11), Offset(8, 7), Offset(12, 3)],
    [Offset(4, 21), Offset(6, 14), Offset(18, 14), Offset(20, 21)],
  ],
  HudIconData.timer: [
    [
      Offset(9, 4),
      Offset(15, 4),
      Offset(20, 9),
      Offset(20, 15),
      Offset(15, 20),
      Offset(9, 20),
      Offset(4, 15),
      Offset(4, 9),
      Offset(9, 4),
    ],
    [Offset(12, 8), Offset(12, 12), Offset(15, 14)],
    [Offset(10, 1.5), Offset(14, 1.5)],
  ],
  HudIconData.stats: [
    [Offset(3, 3), Offset(3, 21), Offset(21, 21)],
    [Offset(6, 17), Offset(10, 11), Offset(14, 14), Offset(20, 6)],
  ],
  HudIconData.config: [
    [
      Offset(10, 2),
      Offset(14, 2),
      Offset(15, 5),
      Offset(19, 5),
      Offset(22, 10),
      Offset(20, 12),
      Offset(22, 14),
      Offset(19, 19),
      Offset(15, 19),
      Offset(14, 22),
      Offset(10, 22),
      Offset(9, 19),
      Offset(5, 19),
      Offset(2, 14),
      Offset(4, 12),
      Offset(2, 10),
      Offset(5, 5),
      Offset(9, 5),
      Offset(10, 2),
    ],
    [
      Offset(12, 9),
      Offset(15, 12),
      Offset(12, 15),
      Offset(9, 12),
      Offset(12, 9),
    ],
  ],
  HudIconData.more: [
    [Offset(4, 6), Offset(20, 6)],
    [Offset(4, 12), Offset(20, 12)],
    [Offset(4, 18), Offset(20, 18)],
  ],
  HudIconData.add: [
    [Offset(12, 4), Offset(12, 20)],
    [Offset(4, 12), Offset(20, 12)],
  ],
  HudIconData.close: [
    [Offset(5, 5), Offset(19, 19)],
    [Offset(19, 5), Offset(5, 19)],
  ],
  HudIconData.chevronLeft: [
    [Offset(15, 4), Offset(7, 12), Offset(15, 20)],
  ],
  HudIconData.chevronRight: [
    [Offset(9, 4), Offset(17, 12), Offset(9, 20)],
  ],
  HudIconData.collapse: [
    [Offset(12, 5), Offset(5, 12), Offset(12, 19)],
    [Offset(19, 5), Offset(12, 12), Offset(19, 19)],
  ],
  HudIconData.expand: [
    [Offset(5, 5), Offset(12, 12), Offset(5, 19)],
    [Offset(12, 5), Offset(19, 12), Offset(12, 19)],
  ],
  HudIconData.flame: [
    [
      Offset(12, 2),
      Offset(17, 9),
      Offset(19, 14),
      Offset(16, 20),
      Offset(12, 22),
      Offset(8, 20),
      Offset(5, 14),
      Offset(8, 9),
      Offset(10, 12),
      Offset(12, 2),
    ],
    [
      Offset(12, 13),
      Offset(14, 17),
      Offset(12, 20),
      Offset(10, 17),
      Offset(12, 13),
    ],
  ],
  HudIconData.edit: [
    [
      Offset(4, 20),
      Offset(5, 15),
      Offset(16, 4),
      Offset(20, 8),
      Offset(9, 19),
      Offset(4, 20),
    ],
    [Offset(13, 7), Offset(17, 11)],
  ],
  HudIconData.delete: [
    [Offset(4, 6), Offset(20, 6)],
    [Offset(9, 6), Offset(9, 3), Offset(15, 3), Offset(15, 6)],
    [Offset(6, 6), Offset(7, 21), Offset(17, 21), Offset(18, 6)],
    [Offset(10, 10), Offset(10, 17)],
    [Offset(14, 10), Offset(14, 17)],
  ],
  HudIconData.archive: [
    [Offset(3, 4), Offset(21, 4), Offset(21, 8), Offset(3, 8), Offset(3, 4)],
    [Offset(5, 8), Offset(5, 20), Offset(19, 20), Offset(19, 8)],
    [Offset(10, 12), Offset(14, 12)],
  ],
  HudIconData.restore: [
    [
      Offset(4, 12),
      Offset(7, 6),
      Offset(13, 4),
      Offset(19, 7),
      Offset(21, 13),
      Offset(18, 19),
      Offset(12, 21),
      Offset(7, 19),
    ],
    [Offset(1, 9), Offset(4, 12), Offset(8, 10)],
  ],
  HudIconData.calendar: [
    [Offset(3, 5), Offset(21, 5), Offset(21, 21), Offset(3, 21), Offset(3, 5)],
    [Offset(3, 10), Offset(21, 10)],
    [Offset(8, 2), Offset(8, 7)],
    [Offset(16, 2), Offset(16, 7)],
  ],
  HudIconData.play: [
    [Offset(7, 4), Offset(19, 12), Offset(7, 20), Offset(7, 4)],
  ],
  HudIconData.pause: [
    [Offset(8, 5), Offset(8, 19)],
    [Offset(16, 5), Offset(16, 19)],
  ],
  HudIconData.widget: [
    [
      Offset(3, 4),
      Offset(21, 4),
      Offset(21, 20),
      Offset(3, 20),
      Offset(3, 4),
    ],
    [Offset(12, 20), Offset(12, 12), Offset(21, 12)],
  ],
  HudIconData.stop: [
    [Offset(6, 6), Offset(18, 6), Offset(18, 18), Offset(6, 18), Offset(6, 6)],
  ],
  HudIconData.check: [
    [Offset(4, 12), Offset(10, 18), Offset(20, 6)],
  ],
  HudIconData.warning: [
    [Offset(12, 3), Offset(22, 20), Offset(2, 20), Offset(12, 3)],
    [Offset(12, 9), Offset(12, 14)],
    [Offset(12, 16.5), Offset(12, 17.5)],
  ],
  HudIconData.skull: [
    [
      Offset(6, 3),
      Offset(18, 3),
      Offset(21, 7),
      Offset(21, 13),
      Offset(17, 16),
      Offset(17, 21),
      Offset(7, 21),
      Offset(7, 16),
      Offset(3, 13),
      Offset(3, 7),
      Offset(6, 3),
    ],
    [Offset(6, 9), Offset(10, 9), Offset(10, 12), Offset(7, 12), Offset(6, 9)],
    [
      Offset(14, 9),
      Offset(18, 9),
      Offset(17, 12),
      Offset(14, 12),
      Offset(14, 9),
    ],
    [Offset(12, 13), Offset(13, 15), Offset(11, 15), Offset(12, 13)],
    [Offset(10, 18), Offset(10, 21)],
    [Offset(14, 18), Offset(14, 21)],
  ],
};

class HudIcon extends StatelessWidget {
  const HudIcon(
    this.icon, {
    super.key,
    required this.color,
    this.size = 24,
    this.glow = GlowLevel.none,
  });

  final HudIconData icon;
  final Color color;
  final double size;
  final GlowLevel glow;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: PolylinePainter(
        _shapes[icon]!,
        color,
        effectiveGlow(context, glow),
      ),
    );
  }
}

/// A set of polylines on a 24x24 grid.
typedef Glyph = List<List<Offset>>;

/// Draws any [Glyph] (used by [HudIcon] and the habit glyphs).
class GlyphIcon extends StatelessWidget {
  const GlyphIcon(
    this.glyph, {
    super.key,
    required this.color,
    this.size = 24,
    this.glow = GlowLevel.none,
  });

  final Glyph glyph;
  final Color color;
  final double size;
  final GlowLevel glow;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: PolylinePainter(glyph, color, effectiveGlow(context, glow)),
  );
}

class PolylinePainter extends CustomPainter {
  PolylinePainter(this.lines, this.color, this.glow);
  final Glyph lines;
  final Color color;
  final GlowLevel glow;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    final path = Path();
    for (final line in lines) {
      path.moveTo(line.first.dx * s, line.first.dy * s);
      for (final p in line.skip(1)) {
        path.lineTo(p.dx * s, p.dy * s);
      }
      if (line.length > 2 && line.first == line.last) path.close();
    }
    strokeGlow(canvas, path, color, 2 * s.clamp(0.75, 2.0), glow);
  }

  @override
  bool shouldRepaint(PolylinePainter o) =>
      o.lines != lines || o.color != color || o.glow != glow;
}
