import 'package:flutter/widgets.dart';

import '../../app/settings.dart';
import '../../l10n/strings.dart';
import '../../theme/crt_settings.dart';
import '../../theme/glow.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/glass_backdrop.dart';

/// Live preview for DISPLAY: two small screens, dark and light, each drawn
/// in its own theme with scanlines at the chosen CRT intensity. The active
/// theme is outlined; tapping a screen switches to it.
class DisplayPreview extends StatelessWidget {
  const DisplayPreview({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppSettingsScope.of(context);
    final t = HudType.of(context);
    final compact = HudTheme.of(context).compact;
    final platformDark =
        MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final active = switch (s.theme) {
      ThemePref.system => platformDark ? ThemePref.dark : ThemePref.light,
      final other => other,
    };
    Widget screen(ThemePref p) => Expanded(
      child: _MiniScreen(
        colors: switch (p) {
          ThemePref.light => HudColors.light,
          ThemePref.glass => HudColors.glassSky,
          ThemePref.slate => HudColors.slate,
          _ => HudColors.dark,
        },
        compact: compact,
        crt: s.crt,
        active: p == active,
        label: switch (p) {
          ThemePref.light => S.themeLight,
          ThemePref.glass => S.themeGlass,
          ThemePref.slate => S.themeSlate,
          _ => S.themeDark,
        },
        onTap: () => s.theme = p,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HudText(S.preview, style: t.label),
        HudText(S.previewHint, style: t.caption),
        const SizedBox(height: Sp.s2),
        if (compact) ...[
          Row(
            children: [
              screen(ThemePref.dark),
              const SizedBox(width: Sp.s2),
              screen(ThemePref.slate),
            ],
          ),
          const SizedBox(height: Sp.s2),
          Row(
            children: [
              screen(ThemePref.light),
              const SizedBox(width: Sp.s2),
              screen(ThemePref.glass),
            ],
          ),
        ] else
          Row(
            children: [
              screen(ThemePref.dark),
              const SizedBox(width: Sp.s2),
              screen(ThemePref.slate),
              const SizedBox(width: Sp.s2),
              screen(ThemePref.light),
              const SizedBox(width: Sp.s2),
              screen(ThemePref.glass),
            ],
          ),
      ],
    );
  }
}

class _MiniScreen extends StatelessWidget {
  const _MiniScreen({
    required this.colors,
    required this.compact,
    required this.crt,
    required this.active,
    required this.label,
    required this.onTap,
  });
  final HudColors colors;
  final bool compact, active;
  final CrtIntensity crt;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final outer = HudColors.of(context);
    final reduced =
        HudEffects.of(context).reducedMotion ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    return Semantics(
      button: true,
      selected: active,
      label: '${S.preview} $label',
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: reduced ? Duration.zero : Motion.normal,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            border: Border.all(
              color: active ? outer.primaryHot : outer.dim,
              width: active ? 2 : 1,
            ),
          ),
          child: HudTheme(
            colors: colors,
            compact: true,
            child: ExcludeSemantics(child: _content(context)),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context) => Builder(
    builder: (context) {
      final c = HudColors.of(context);
      final t = HudType.of(context);
      return AspectRatio(
        aspectRatio: 16 / 10,
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (c.glass)
                Image.asset(
                  GlassBackdrop.asset,
                  fit: BoxFit.cover,
                  alignment: Alignment.bottomCenter,
                  cacheWidth: 320,
                  excludeFromSemantics: true,
                )
              else
                ColoredBox(color: c.bg),
              // A fixed 192x120 canvas scaled to the tile, so the preview
              // keeps its proportions at any width or text size.
              FittedBox(
                fit: BoxFit.contain,
                alignment: Alignment.topLeft,
                child: MediaQuery.withNoTextScaling(
                  child: SizedBox(
                    width: 192,
                    height: 120,
                    child: Padding(
                      padding: const EdgeInsets.all(Sp.s2),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: HudText(
                                  label,
                                  style: t.caption,
                                  maxLines: 1,
                                ),
                              ),
                              if (active) HudText('[*]', style: t.caption),
                            ],
                          ),
                          Container(height: 1, color: c.primary),
                          const Spacer(),
                          HudText(
                            S.previewSample,
                            style: t.caption,
                            color: c.title,
                            maxLines: 1,
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: HudText('07/09', style: t.h1, color: c.live),
                          ),
                          const Spacer(),
                          Row(
                            children: [
                              HudText(
                                S.previewLive,
                                style: t.caption,
                                color: c.info,
                              ),
                              const SizedBox(width: Sp.s2),
                              HudText(
                                S.previewAlarm,
                                style: t.caption,
                                color: c.alarm,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              IgnorePointer(
                child: CustomPaint(
                  painter: _Scanlines(
                    strength: (c.glass || c.soft) ? 0 : _strength(crt, c.isDark),
                    color: c.isDark
                        ? const Color(0xFF000000)
                        : const Color(0xFF3A2A10),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  /// Scanline alpha per intensity; light mode keeps only faint lines
  /// (spec 21).
  static double _strength(CrtIntensity crt, bool dark) {
    final base = switch (crt) {
      CrtIntensity.off => 0.0,
      CrtIntensity.low => 0.18,
      CrtIntensity.medium => 0.32,
      CrtIntensity.full => 0.5,
    };
    return dark ? base : base * 0.35;
  }
}

class _Scanlines extends CustomPainter {
  _Scanlines({required this.strength, required this.color});
  final double strength;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (strength <= 0) return;
    final p = Paint()..color = color.withValues(alpha: strength);
    for (var y = 0.0; y < size.height; y += 3) {
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1), p);
    }
  }

  @override
  bool shouldRepaint(_Scanlines old) =>
      old.strength != strength || old.color != color;
}
