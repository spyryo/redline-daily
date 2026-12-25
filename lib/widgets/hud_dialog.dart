import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/chamfer.dart';
import '../theme/crt_settings.dart';
import '../theme/glow.dart';
import '../theme/motion.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'hud_panel.dart';
import 'paint_utils.dart';

/// Opens a HUD dialog: all four corners chamfered L, max width 520,
/// 80% black scrim, frame draws in then content. Esc closes. Spec 15.6.
Future<T?> showHudDialog<T>({
  required BuildContext context,
  required String title,
  required Widget body,
  required List<Widget> actions,
  bool alarm = false,
}) {
  final theme = HudTheme.of(context);
  final fx = HudEffects.of(context);
  // Over everything, so the header and the bar dim too.
  return Navigator.of(context, rootNavigator: true).push<T>(
    PageRouteBuilder<T>(
      opaque: false,
      barrierDismissible: true,
      barrierColor: const Color(0xCC000000),
      barrierLabel: title,
      transitionDuration: Motion.normal,
      reverseTransitionDuration: Motion.fast,
      pageBuilder: (ctx, anim, _) => HudTheme(
        colors: theme.colors,
        compact: theme.compact,
        cleanFont: theme.cleanFont,
        child: HudEffects(
          crt: fx.crt,
          reducedMotion: fx.reducedMotion,
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): () =>
                  Navigator.of(ctx).maybePop(),
            },
            child: FocusScope(
              autofocus: true,
              child: _DialogBody(
                anim: anim,
                title: title,
                body: body,
                actions: actions,
                alarm: alarm,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _DialogBody extends StatelessWidget {
  const _DialogBody({
    required this.anim,
    required this.title,
    required this.body,
    required this.actions,
    required this.alarm,
  });

  final Animation<double> anim;
  final String title;
  final Widget body;
  final List<Widget> actions;
  final bool alarm;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final compact = HudTheme.of(context).compact;
    final frame = alarm ? c.alarm : c.primary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Sp.s4),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 520,
            maxHeight: MediaQuery.sizeOf(context).height * 0.9,
          ),
          child: AnimatedBuilder(
            animation: anim,
            builder: (context, child) {
              final draw = (anim.value / 0.7).clamp(0.0, 1.0);
              final fade = ((anim.value - 0.6) / 0.4).clamp(0.0, 1.0);
              return CustomPaint(
                painter: ChamferFramePainter(
                  fill: c.chrome,
                  frame: frame,
                  frameWidth: Stroke.heavy,
                  cut: Chamfer.l,
                  corners: Corners.all,
                  dots: c.primary.withValues(alpha: c.isDark ? 0.06 : 0.05),
                  glow: effectiveGlow(context, GlowLevel.g2),
                  progress: draw,
                ),
                child: Opacity(opacity: fade, child: child),
              );
            },
            child: Padding(
              padding: EdgeInsets.all(compact ? Sp.s4 : Sp.s5),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TitleCaption(
                      title,
                      color: alarm ? c.alarm : c.title,
                      style: HudType.of(context).h2,
                    ),
                  ),
                  const SizedBox(height: Sp.s4),
                  Flexible(child: SingleChildScrollView(child: body)),
                  if (actions.isNotEmpty) const SizedBox(height: Sp.s5),
                  if (actions.isNotEmpty)
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: Sp.s3,
                      runSpacing: Sp.s3,
                      children: actions,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
