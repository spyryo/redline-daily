import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../theme/chamfer.dart';
import '../theme/crt_settings.dart';
import '../theme/glow.dart';
import '../theme/motion.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'paint_utils.dart';
import '../effects/motion_widgets.dart';

enum PanelVariant { standard, hero, alarm, flat }

enum LampState { live, idle, alarm }

/// The reusable section container used on every screen. Spec 15.3.
class HudPanel extends StatefulWidget {
  const HudPanel({
    super.key,
    this.title,
    this.action,
    this.lamp = LampState.idle,
    this.active = true,
    this.animateIn = true,
    this.staggerIndex = 0,
    required this.child,
  }) : variant = PanelVariant.standard;

  const HudPanel.hero({
    super.key,
    this.title,
    this.action,
    this.lamp = LampState.live,
    this.active = true,
    this.animateIn = true,
    this.staggerIndex = 0,
    required this.child,
  }) : variant = PanelVariant.hero;

  const HudPanel.alarm({
    super.key,
    this.title,
    this.action,
    this.active = true,
    this.animateIn = true,
    this.staggerIndex = 0,
    required this.child,
  }) : variant = PanelVariant.alarm,
       lamp = LampState.alarm;

  const HudPanel.flat({super.key, required this.child})
    : variant = PanelVariant.flat,
      title = null,
      action = null,
      lamp = LampState.idle,
      active = true,
      animateIn = false,
      staggerIndex = 0;

  final PanelVariant variant;
  final String? title;
  final Widget? action;
  final LampState lamp;

  /// Frame at 100% when active, 55% when unfocused.
  final bool active;
  final bool animateIn;

  /// Position in a staggered list (40 ms per step, max 8).
  final int staggerIndex;
  final Widget child;

  @override
  State<HudPanel> createState() => _HudPanelState();
}

class _HudPanelState extends State<HudPanel> with TickerProviderStateMixin {
  late final AnimationController _draw = AnimationController(
    vsync: this,
    duration: Motion.fast,
  );
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: Motion.micro,
  );
  late final AnimationController _blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  );
  Timer? _delay;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final c = HudColors.of(context);
    final reduce =
        HudEffects.of(context).reducedMotion ||
        MediaQuery.maybeDisableAnimationsOf(context) == true;
    if (!_started) {
      _started = true;
      if (!widget.animateIn || reduce) {
        _draw.value = 1;
        _fade.value = 1;
      } else {
        final skipPerimeter = c.soft || c.glass;
        final step = widget.staggerIndex.clamp(0, 4);
        void run() {
          if (!mounted) return;
          if (skipPerimeter) {
            _draw.value = 1;
            _fade.forward(from: 0.35);
          } else {
            _draw.forward();
            _fade.forward(from: 0.25);
          }
        }

        if (step == 0) {
          run();
        } else {
          _delay = Timer(Duration(milliseconds: 14 * step), run);
        }
      }
    }
    if (widget.variant == PanelVariant.alarm && !reduce) {
      if (!_blink.isAnimating) _blink.repeat();
    } else {
      _blink.stop();
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    _draw.dispose();
    _fade.dispose();
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final compact = HudTheme.of(context).compact;
    final v = widget.variant;
    final hero = v == PanelVariant.hero;
    final alarm = v == PanelVariant.alarm;
    final flat = v == PanelVariant.flat;
    final cut = hero ? Chamfer.l : (flat ? Chamfer.s : Chamfer.m);
    final frameW = hero ? Stroke.heavy : Stroke.normal;
    final base = alarm ? c.alarm : c.primary;
    final frame = flat
        ? base.withValues(alpha: 0.4)
        : c.soft
        ? base.withValues(alpha: widget.active ? 0.35 : 0.2)
        : base.withValues(alpha: widget.active ? 1 : 0.55);
    final pad = compact ? Sp.s4 : Sp.s5;
    final glow = effectiveGlow(context, hero ? GlowLevel.g2 : GlowLevel.none);

    final lampColor = switch (widget.lamp) {
      LampState.live => c.live,
      LampState.idle => c.dim,
      LampState.alarm => c.alarm,
    };

    final Widget body = Padding(
      padding: EdgeInsets.all(flat ? Sp.s3 : pad),
      child: widget.child,
    );

    Widget content = flat
        ? body
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(
                height: hero ? 40 : 32,
                title: widget.title ?? '',
                titleColor: alarm ? c.alarm : c.title,
                lamp: AnimatedBuilder(
                  animation: _blink,
                  builder: (_, _) => Opacity(
                    opacity: alarm && _blink.value > 0.5 ? 0.15 : 1,
                    child: Pulse(
                      enabled: widget.lamp == LampState.live && !c.soft,
                      child: StatusLamp(color: lampColor),
                    ),
                  ),
                ),
                action: widget.action,
                padding: pad,
                hero: hero,
              ),
              Container(
                height: Stroke.hairline,
                color: frame.withValues(alpha: 0.5),
              ),
              body,
            ],
          );

    content = FadeTransition(opacity: _fade, child: content);

    final Widget panel = AnimatedBuilder(
      animation: _draw,
      builder: (context, child) => CustomPaint(
        painter: ChamferFramePainter(
          fill: c.surface,
          frame: frame,
          frameWidth: c.soft ? Stroke.hairline : frameW,
          cut: cut,
          corners: Corners.signature,
          dots: c.soft
              ? null
              : c.primary.withValues(alpha: c.isDark ? 0.06 : 0.05),
          glow: glow,
          progress: Motion.normalCurve.transform(_draw.value),
        ),
        foregroundPainter: flat || c.glass || c.soft
            ? null
            : _DecorPainter(
                bracket: alarm ? c.alarm : c.primaryHot,
                tick: c.primary.withValues(alpha: 0.5),
                visible: _draw.value >= 1,
              ),
        child: child,
      ),
      child: content,
    );
    if (!c.glass || flat) return panel;
    // Frosted glass: blur the photo behind the panel. Grouped filters share
    // one backdrop read per frame (see GlassBackdrop's BackdropGroup).
    return ClipPath(
      clipper: _GlassClip(cut),
      child: BackdropFilter.grouped(
        filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: panel,
      ),
    );
  }
}

class _GlassClip extends CustomClipper<Path> {
  _GlassClip(this.cut);
  final double cut;
  @override
  Path getClip(Size size) =>
      chamferPath(Offset.zero & size, cut, Corners.signature);
  @override
  bool shouldReclip(_GlassClip old) => old.cut != cut;
}

class _Header extends StatelessWidget {
  const _Header({
    required this.height,
    required this.title,
    required this.titleColor,
    required this.lamp,
    required this.action,
    required this.padding,
    required this.hero,
  });

  final double height;
  final String title;
  final Color titleColor;
  final Widget lamp;
  final Widget? action;
  final double padding;
  final bool hero;

  @override
  Widget build(BuildContext context) {
    final t = HudType.of(context);
    return SizedBox(
      height: height,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: padding),
        child: Row(
          children: [
            lamp,
            const SizedBox(width: Sp.s2),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: TitleCaption(
                  title,
                  color: titleColor,
                  style: hero ? t.h2 : t.label,
                ),
              ),
            ),
            ?action,
          ],
        ),
      ),
    );
  }
}

/// Boxed yellow caption with a 4 px top-left chamfer. Spec 15.3.
class TitleCaption extends StatelessWidget {
  const TitleCaption(this.text, {super.key, this.color, this.style});
  final String text;
  final Color? color;
  final HudTextStyle? style;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final col = color ?? c.title;
    return CustomPaint(
      painter: ChamferFramePainter(
        fill: const Color(0x00000000),
        frame: col.withValues(alpha: 0.8),
        frameWidth: Stroke.hairline,
        cut: 4,
        corners: Corners.topLeftOnly,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Sp.s2, 2, Sp.s2, 1),
        child: HudText(
          text,
          style: style ?? HudType.of(context).label,
          color: col,
          glow: GlowLevel.g2,
          maxLines: 1,
        ),
      ),
    );
  }
}

/// Orange corner brackets on the square corners + registration ticks.
class _DecorPainter extends CustomPainter {
  _DecorPainter({
    required this.bracket,
    required this.tick,
    required this.visible,
  });
  final Color bracket;
  final Color tick;
  final bool visible;

  @override
  void paint(Canvas canvas, Size size) {
    if (!visible) return;
    const arm = 12.0;
    final b = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = Stroke.heavy
      ..strokeCap = StrokeCap.square
      ..color = bracket;
    final w = size.width, h = size.height;
    // top-right
    canvas.drawPath(
      Path()
        ..moveTo(w - arm, 0)
        ..lineTo(w, 0)
        ..lineTo(w, arm),
      b,
    );
    // bottom-left
    canvas.drawPath(
      Path()
        ..moveTo(0, h - arm)
        ..lineTo(0, h)
        ..lineTo(arm, h),
      b,
    );
    final t = Paint()
      ..strokeWidth = Stroke.hairline
      ..color = tick;
    for (final dx in [-24.0, 0.0, 24.0]) {
      final x = w / 2 + dx;
      canvas.drawLine(Offset(x, 0), Offset(x, 6), t);
      canvas.drawLine(Offset(x, h - 6), Offset(x, h), t);
    }
  }

  @override
  bool shouldRepaint(_DecorPainter o) =>
      o.bracket != bracket || o.tick != tick || o.visible != visible;
}
