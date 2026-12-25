import 'package:flutter/widgets.dart';

import '../audio/sound_service.dart';
import '../theme/chamfer.dart';
import '../theme/glow.dart';
import '../theme/motion.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'interactive.dart';
import 'paint_utils.dart';

enum ButtonKind { primary, secondary, danger }

/// Chamfered button (S chamfer, top-left + bottom-right). Spec 15.6.
class HudButton extends StatelessWidget {
  const HudButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = ButtonKind.primary,
    this.icon,
  });

  const HudButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  }) : kind = ButtonKind.secondary;

  const HudButton.danger({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  }) : kind = ButtonKind.danger;

  final String label;
  final VoidCallback? onPressed;
  final ButtonKind kind;
  final Widget? icon;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final compact = HudTheme.of(context).compact;
    final t = HudType.of(context);
    return Interactive(
      onTap: onPressed == null
          ? null
          : () {
              SoundScope.of(context).play(Sfx.uiClick);
              onPressed!();
            },
      semanticLabel: label,
      builder: (context, s) {
        late Color fill, frame, text;
        late double frameW;
        var glow = GlowLevel.none;
        switch (kind) {
          case ButtonKind.primary:
            frameW = Stroke.heavy;
            if (!s.enabled) {
              fill = c.dim;
              frame = c.dim;
              text = c.onFill;
            } else if (s.pressed) {
              fill = c.primary;
              frame = c.primary;
              text = c.onFill;
            } else {
              fill = s.hovered
                  ? Color.lerp(c.primaryHot, const Color(0xFFFFFFFF), 0.1)!
                  : c.primaryHot;
              frame = fill;
              text = c.onFill;
              if (s.hovered) glow = GlowLevel.g2;
            }
          case ButtonKind.secondary:
          case ButtonKind.danger:
            final base = kind == ButtonKind.danger ? c.alarm : c.primary;
            final hot = kind == ButtonKind.danger ? c.alarm : c.primaryHot;
            frameW = Stroke.normal;
            if (!s.enabled) {
              fill = const Color(0x00000000);
              frame = c.dim;
              text = c.dim;
            } else {
              frame = s.hovered || s.pressed ? hot : base;
              text = frame;
              fill = s.pressed
                  ? hot.withValues(alpha: 0.25)
                  : s.hovered
                  ? hot.withValues(alpha: 0.10)
                  : const Color(0x00000000);
            }
        }
        return AnimatedScale(
          scale: s.pressed ? 0.97 : 1,
          duration: const Duration(milliseconds: 60),
          curve: Motion.microCurve,
          child: CustomPaint(
            painter: ChamferFramePainter(
              fill: fill,
              frame: frame,
              frameWidth: frameW,
              cut: Chamfer.s,
              corners: Corners.signature,
              glow: effectiveGlow(context, glow),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: compact ? 48 : 40,
                minWidth: compact ? 48 : 40,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Sp.s4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (icon != null) ...[
                      IconTheme(
                        data: IconThemeData(color: text, size: 16),
                        child: icon!,
                      ),
                      const SizedBox(width: Sp.s2),
                    ],
                    HudText(
                      label,
                      style: t.label,
                      color: text,
                      glow: GlowLevel.none,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Square icon button. Frame only on hover/pressed.
class HudIconButton extends StatelessWidget {
  const HudIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.semanticLabel,
  });

  final Widget icon;
  final VoidCallback? onPressed;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final size = HudTheme.of(context).compact ? 48.0 : 40.0;
    return Interactive(
      onTap: onPressed == null
          ? null
          : () {
              SoundScope.of(context).play(Sfx.uiClick);
              onPressed!();
            },
      semanticLabel: semanticLabel,
      builder: (context, s) {
        final col = !s.enabled
            ? c.dim
            : (s.hovered || s.pressed ? c.primaryHot : c.primary);
        return SizedBox.square(
          dimension: size,
          child: CustomPaint(
            painter: ChamferFramePainter(
              fill: s.pressed
                  ? c.primaryHot.withValues(alpha: 0.2)
                  : const Color(0x00000000),
              frame: s.hovered || s.pressed ? col : const Color(0x00000000),
              frameWidth: Stroke.normal,
              cut: Chamfer.s,
              corners: Corners.signature,
            ),
            child: Center(
              child: IconTheme(
                data: IconThemeData(color: col, size: 20),
                child: icon,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Destructive button: the frame fills red over 700 ms while held.
class HoldToConfirmButton extends StatefulWidget {
  const HoldToConfirmButton({
    super.key,
    required this.label,
    required this.onConfirmed,
  });

  final String label;
  final VoidCallback onConfirmed;

  @override
  State<HoldToConfirmButton> createState() => _HoldToConfirmButtonState();
}

class _HoldToConfirmButtonState extends State<HoldToConfirmButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _a =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 700),
      )..addStatusListener((st) {
        if (st == AnimationStatus.completed) {
          widget.onConfirmed();
          _a.value = 0;
        }
      });

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final compact = HudTheme.of(context).compact;
    return Semantics(
      button: true,
      label: widget.label,
      onLongPress: widget.onConfirmed,
      child: Listener(
        onPointerDown: (_) => _a.forward(),
        onPointerUp: (_) => _a.reverse(),
        onPointerCancel: (_) => _a.reverse(),
        child: AnimatedBuilder(
          animation: _a,
          builder: (context, _) => CustomPaint(
            painter: _HoldPainter(c.alarm, _a.value),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: compact ? 48 : 40),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Sp.s4),
                child: Center(
                  widthFactor: 1,
                  child: HudText(
                    widget.label,
                    style: HudType.of(context).label,
                    color: _a.value > 0.5 ? c.onFill : c.alarm,
                    glow: GlowLevel.none,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HoldPainter extends CustomPainter {
  _HoldPainter(this.color, this.t);
  final Color color;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final path = chamferPath(
      (Offset.zero & size).deflate(Stroke.normal / 2),
      Chamfer.s,
      Corners.signature,
    );
    canvas.save();
    canvas.clipPath(path);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width * t, size.height),
      Paint()..color = color,
    );
    canvas.restore();
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = Stroke.normal
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_HoldPainter o) => o.t != t || o.color != color;
}
