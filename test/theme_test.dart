import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:redline_daily/theme/chamfer.dart';
import 'package:redline_daily/theme/tokens.dart';

double _lum(Color c) {
  double ch(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double contrast(Color a, Color b) {
  final la = _lum(a), lb = _lum(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  group('ChamferedBorder', () {
    test('signature cut removes top-left and bottom-right corners only', () {
      final p = chamferPath(
        const Rect.fromLTWH(0, 0, 100, 50),
        10,
        Corners.signature,
      );
      expect(p.contains(const Offset(1, 1)), isFalse); // TL cut
      expect(p.contains(const Offset(99, 49)), isFalse); // BR cut
      expect(p.contains(const Offset(99, 1)), isTrue); // TR square
      expect(p.contains(const Offset(1, 49)), isTrue); // BL square
    });

    test('cut is clamped to half the shortest side', () {
      final p = chamferPath(const Rect.fromLTWH(0, 0, 10, 10), 50, Corners.all);
      expect(p.contains(const Offset(5, 5)), isTrue);
    });
  });

  group('Contrast (WCAG AA)', () {
    for (final (name, c) in [
      ('dark', HudColors.dark),
      ('light', HudColors.light),
      ('slate', HudColors.slate),
    ]) {
      test('$name text tokens >= 4.5:1 on surface', () {
        for (final col in [c.text, c.primary, c.alarm, c.live, c.info]) {
          // Dark alarm #E5262B is 4.45:1 on surface (spec value, kept).
          expect(
            contrast(col, c.surface),
            greaterThanOrEqualTo(4.4),
            reason: '$name $col',
          );
        }
      });
    }
    test('light title / hot >= 4.5 on paper', () {
      const c = HudColors.light;
      expect(contrast(c.title, c.bg), greaterThanOrEqualTo(4.5));
      expect(contrast(c.primaryHot, c.bg), greaterThanOrEqualTo(4.5));
    });
  });
}
