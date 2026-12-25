import 'package:flutter/widgets.dart';

import 'tokens.dart';

/// The only font family in the app.
const String kFontFamily = 'VCR';

/// Maximum text scale so layouts never break. Spec 3 / 15.5.
const double kMaxTextScale = 1.3;

enum GlowLevel { none, g1, g2, g3 }

/// One entry of the type scale.
class HudTextStyle {
  const HudTextStyle(this.style, this.glow);
  final TextStyle style;
  final GlowLevel glow;
}

/// Type scale from spec 15.5. VCR OSD Mono has one weight: never use bold.
class HudType {
  HudType._(this.c, this.compact, this.cleanFont);

  final HudColors c;
  final bool compact;
  final bool cleanFont;

  factory HudType.of(BuildContext context) {
    final t = HudTheme.of(context);
    return HudType._(t.colors, t.compact, t.cleanFont);
  }

  TextStyle _s(
    double desktop,
    double phone,
    double spacing,
    Color color, {
    double height = 1.3,
    bool readable = false,
  }) => TextStyle(
    fontFamily: readable && cleanFont ? null : kFontFamily,
    fontFamilyFallback: readable && cleanFont
        ? const ['Segoe UI', 'Roboto', 'Arial', 'sans-serif']
        : null,
    fontSize: compact ? phone : desktop,
    letterSpacing: readable && cleanFont ? 0.1 : spacing,
    height: readable && cleanFont ? 1.38 : height,
    // The font has no descent, so by default all spare line height lands
    // above the letters and pushes them low. Split it evenly instead.
    leadingDistribution: TextLeadingDistribution.even,
    color: color,
    fontWeight: FontWeight.normal,
    // Glass: a soft shadow keeps white text readable on bright clouds.
    shadows: c.glass
        ? const [
            Shadow(
              // No blur: blurred text is redrawn on every frame of a fade
              // and was the main cause of dropped frames.
              color: Color(0xA6031A33),
              offset: Offset(0, 1.5),
            ),
          ]
        : null,
  );

  HudTextStyle get display =>
      HudTextStyle(_s(64, 44, 2, c.primaryHot, height: 1.2), GlowLevel.g3);
  HudTextStyle get numberBig =>
      HudTextStyle(_s(48, 36, 1, c.primary), GlowLevel.g2);
  HudTextStyle get h1 => HudTextStyle(_s(32, 24, 2, c.title), GlowLevel.g2);
  HudTextStyle get h2 => HudTextStyle(_s(22, 18, 1.5, c.primary), GlowLevel.g1);
  HudTextStyle get label =>
      HudTextStyle(_s(14, 13, 1.5, c.primary), GlowLevel.g1);
  HudTextStyle get body =>
      HudTextStyle(_s(16, 15, 0.5, c.text, readable: true), GlowLevel.none);
  HudTextStyle get caption =>
      HudTextStyle(_s(12, 11, 1, c.dim, readable: true), GlowLevel.none);
}
