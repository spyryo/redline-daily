import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/chamfer.dart';
import '../theme/crt_settings.dart';
import '../theme/motion.dart';
import '../theme/tokens.dart';
import 'paint_utils.dart';

/// Interaction state shared by every control: default, hover, pressed,
/// focused, disabled (spec 15.6).
class InteractState {
  const InteractState({
    this.hovered = false,
    this.pressed = false,
    this.focused = false,
    this.enabled = true,
  });
  final bool hovered, pressed, focused, enabled;
}

/// Handles mouse, touch and keyboard (Enter/Space) for a control, and draws
/// the keyboard focus ring.
class Interactive extends StatefulWidget {
  const Interactive({
    super.key,
    required this.builder,
    this.onTap,
    this.onLongPressStart,
    this.onLongPressEnd,
    this.cut = 6,
    this.corners = Corners.signature,
    this.semanticLabel,
    this.isButton = true,
    this.toggled,
  });

  final Widget Function(BuildContext, InteractState) builder;
  final VoidCallback? onTap;
  final VoidCallback? onLongPressStart;
  final VoidCallback? onLongPressEnd;
  final double cut;
  final Corners corners;
  final String? semanticLabel;
  final bool isButton;
  final bool? toggled;

  @override
  State<Interactive> createState() => _InteractiveState();
}

class _InteractiveState extends State<Interactive>
    with SingleTickerProviderStateMixin {
  bool _hover = false, _press = false, _focus = false;

  /// Tap ping: a chamfered outline that expands and fades after a tap.
  late final AnimationController _ping = AnimationController(
    vsync: this,
    duration: Motion.slow,
  );

  bool get _reduced =>
      HudEffects.of(context).reducedMotion ||
      (MediaQuery.maybeDisableAnimationsOf(context) ?? false);

  void _tap() {
    if (!_reduced) _ping.forward(from: 0);
    widget.onTap?.call();
  }

  @override
  void dispose() {
    _ping.dispose();
    super.dispose();
  }

  bool get _enabled => widget.onTap != null || widget.onLongPressStart != null;

  @override
  Widget build(BuildContext context) {
    final showRing =
        _focus &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final state = InteractState(
      hovered: _hover && _enabled,
      pressed: _press && _enabled,
      focused: _focus,
      enabled: _enabled,
    );
    return Semantics(
      button: widget.isButton,
      toggled: widget.toggled,
      enabled: _enabled,
      label: widget.semanticLabel,
      child: FocusableActionDetector(
        enabled: _enabled,
        mouseCursor: _enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowHoverHighlight: (v) => setState(() => _hover = v),
        onShowFocusHighlight: (v) => setState(() => _focus = v),
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => _tap(),
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: _enabled ? (_) => setState(() => _press = true) : null,
          onTapUp: _enabled ? (_) => setState(() => _press = false) : null,
          onTapCancel: () => setState(() => _press = false),
          onTap: widget.onTap == null ? null : _tap,
          onLongPressStart: widget.onLongPressStart == null
              ? null
              : (_) {
                  setState(() => _press = true);
                  widget.onLongPressStart!();
                },
          onLongPressEnd: widget.onLongPressEnd == null
              ? null
              : (_) {
                  setState(() => _press = false);
                  widget.onLongPressEnd!();
                },
          child: FocusRing(
            visible: showRing,
            cut: widget.cut,
            corners: widget.corners,
            child: _feedback(context, widget.builder(context, state)),
          ),
        ),
      ),
    );
  }

  /// Press: a quick 0.96 squash. Tap: the ping outline. Both off with
  /// reduced motion.
  Widget _feedback(BuildContext context, Widget child) {
    if (_reduced) return child;
    final c = HudColors.of(context);
    return AnimatedScale(
      scale: _press ? 0.96 : 1,
      duration: Motion.micro,
      curve: Motion.microCurve,
      child: CustomPaint(
        foregroundPainter: _PingPainter(
          t: _ping,
          color: c.primaryHot,
          cut: widget.cut,
          corners: widget.corners,
        ),
        child: child,
      ),
    );
  }
}

class _PingPainter extends CustomPainter {
  _PingPainter({
    required this.t,
    required this.color,
    required this.cut,
    required this.corners,
  }) : super(repaint: t);
  final Animation<double> t;
  final Color color;
  final double cut;
  final Corners corners;

  @override
  void paint(Canvas canvas, Size size) {
    final v = t.value;
    if (v <= 0 || v >= 1) return;
    final e = Curves.easeOutCubic.transform(v);
    final grow = 2 + 8 * e;
    final r = (Offset.zero & size).inflate(grow);
    canvas.drawPath(
      chamferPath(r, cut + grow * 0.5, corners),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = color.withValues(alpha: 0.7 * (1 - e)),
    );
  }

  @override
  bool shouldRepaint(_PingPainter old) =>
      old.color != color || old.cut != cut || old.corners != corners;
}
