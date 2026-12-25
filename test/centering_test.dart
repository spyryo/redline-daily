import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:redline_daily/theme/crt_settings.dart';
import 'package:redline_daily/theme/glow.dart';
import 'package:redline_daily/theme/tokens.dart';
import 'package:redline_daily/theme/typography.dart';

/// Measures the painted pixels of centred text: the ink must sit in the
/// middle of its box, not just the text's layout rectangle.
void main() {
  setUpAll(() async {
    final l = FontLoader('VCR')
      ..addFont(rootBundle.load('assets/fonts/VCR_OSD_MONO_1.001.ttf'));
    await l.load();
  });

  for (final (name, pick) in <(String, HudTextStyle Function(HudType))>[
    ('caption', (t) => t.caption),
    ('label', (t) => t.label),
    ('h2', (t) => t.h2),
    ('h1', (t) => t.h1),
    ('numberBig', (t) => t.numberBig),
    ('display', (t) => t.display),
  ]) {
    testWidgets('$name is centred in its box', (t) async {
      final key = GlobalKey();
      const size = 200.0;
      await t.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: HudTheme(
              colors: HudColors.dark,
              compact: false,
              child: HudEffects(
                crt: CrtIntensity.off,
                reducedMotion: true,
                child: Center(
                  child: RepaintBoundary(
                    key: key,
                    child: SizedBox.square(
                      dimension: size,
                      child: Center(
                        child: Builder(
                          builder: (ctx) =>
                              HudText('H0H', style: pick(HudType.of(ctx))),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      late ByteData px;
      const k = 4;
      await t.runAsync(() async {
        final r =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final img = await r.toImage(pixelRatio: k.toDouble());
        px = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      });
      const n = 200 * k;
      var top = n, bottom = 0, left = n, right = 0;
      for (var y = 0; y < n; y++) {
        for (var x = 0; x < n; x++) {
          if (px.getUint8((y * n + x) * 4 + 3) > 100) {
            top = math.min(top, y);
            bottom = math.max(bottom, y);
            left = math.min(left, x);
            right = math.max(right, x);
          }
        }
      }
      final dy = (top + bottom + 1 - n) / 2 / k;
      final dx = (left + right + 1 - n) / 2 / k;
      debugPrint(
        '$name off by x ${dx.toStringAsFixed(2)} y ${dy.toStringAsFixed(2)}',
      );
      expect(dy.abs(), lessThan(0.75), reason: 'vertical');
      expect(dx.abs(), lessThan(0.75), reason: 'horizontal');
    });
  }
}
