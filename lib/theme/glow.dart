import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'crt_settings.dart';
import 'tokens.dart';
import 'typography.dart';

/// Glow levels from spec 15.4: (sigma, alpha).
const Map<GlowLevel, (double, double)> kGlowSpec = {
  GlowLevel.g1: (3, 0.35),
  GlowLevel.g2: (6, 0.50),
  GlowLevel.g3: (12, 0.70),
};

/// Applies the CRT-intensity and theme rules to a requested glow level.
GlowLevel effectiveGlow(BuildContext context, GlowLevel requested) {
  if (requested == GlowLevel.none) return GlowLevel.none;
  if (!HudTheme.of(context).colors.isDark) return GlowLevel.none;
  return switch (HudEffects.of(context).crt) {
    CrtIntensity.off => GlowLevel.none,
    CrtIntensity.low => GlowLevel.g1,
    CrtIntensity.medium || CrtIntensity.full => requested,
  };
}

/// Blurred copy of [child] drawn behind it. The glow colour is the child's
/// own colour. Never nest a Glow inside a Glow.
class Glow extends StatelessWidget {
  const Glow({super.key, required this.level, required this.child});

  final GlowLevel level;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    assert(
      context.findAncestorWidgetOfExactType<Glow>() == null,
      'Nested Glow: a Glow inside a Glow is a bug (spec 15.4).',
    );
    final lvl = effectiveGlow(context, level);
    if (lvl == GlowLevel.none) return child;
    final (sigma, alpha) = kGlowSpec[lvl]!;
    return RepaintBoundary(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(
                    sigmaX: sigma,
                    sigmaY: sigma,
                    tileMode: TileMode.decal,
                  ),
                  child: Opacity(opacity: alpha, child: child),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// Text in the HUD type scale, with the right glow (dark) or crisp offset
/// outline (light).
class HudText extends StatelessWidget {
  const HudText(
    this.text, {
    super.key,
    required this.style,
    this.color,
    this.glow,
    this.upper = true,
    this.textAlign,
    this.maxLines,
  });

  final String text;
  final HudTextStyle style;
  final Color? color;
  final GlowLevel? glow;

  /// Uppercase the string. Set false for user-entered content.
  final bool upper;
  final TextAlign? textAlign;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    var ts = style.style;
    if (color != null) ts = ts.copyWith(color: color);
    final level = glow ?? style.glow;
    if (!c.isDark && level != GlowLevel.none) {
      // Light mode: 1 px darker offset outline instead of glow (spec 15.4).
      ts = ts.copyWith(
        shadows: [
          Shadow(
            offset: const Offset(1, 1),
            color: Color.lerp(ts.color, c.text, 0.6)!.withValues(alpha: 0.35),
          ),
        ],
      );
    }
    // Dark letters on a bright button: a shadow would only smudge them.
    if (c.glass && ts.color == c.onFill) ts = ts.copyWith(shadows: const []);
    final t = Text(
      upper ? text.toUpperCase() : text,
      style: ts,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
    );
    return Glow(level: level, child: t);
  }
}
