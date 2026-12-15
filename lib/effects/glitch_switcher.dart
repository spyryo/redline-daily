import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../theme/crt_settings.dart';

import '../theme/motion.dart';
import '../theme/tokens.dart';

/// Plays the glitch transition (spec 15.7 / 19.4) whenever [switchKey]
/// changes: the outgoing frame slices and RGB-splits out (90 ms), then the
/// incoming one slices in (90 ms), stepped every 30 ms.
///
/// The live child is never duplicated (branch navigators hold GlobalKeys), so
/// the effect is painted from snapshots taken with `toImageSync`.
/// With reduced motion it is a 100 ms cross-fade instead.
class GlitchSwitcher extends StatefulWidget {
  const GlitchSwitcher({
    super.key,
    required this.switchKey,
    required this.reducedMotion,
    required this.child,
  });

  final Object switchKey;
  final bool reducedMotion;
  final Widget child;

  @override
  State<GlitchSwitcher> createState() => _GlitchSwitcherState();
}

class _GlitchSwitcherState extends State<GlitchSwitcher>
    with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(
    vsync: this,
    duration: Motion.glitchTransition,
    value: 1,
  );
  final _rng = math.Random();
  double _jitterSign = 1;

  @override
  void didUpdateWidget(GlitchSwitcher old) {
    super.didUpdateWidget(old);
    if (old.switchKey == widget.switchKey) return;
    _jitterSign = _rng.nextBool() ? 1 : -1;
    _a.duration = widget.reducedMotion
        ? const Duration(milliseconds: 70)
        : Motion.glitchTransition;
    _a.forward(from: 0);
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final plain = widget.reducedMotion || c.soft || c.glass;
    return AnimatedBuilder(
      animation: _a,
      child: widget.child,
      builder: (context, child) {
        if (!_a.isAnimating) return child!;
        final v = Motion.fastCurve.transform(_a.value);
        if (plain) {
          return Opacity(opacity: 0.55 + 0.45 * v, child: child);
        }
        // Lightweight live CRT scan-bar sweep with micro-jitter: zero GPU
        // readbacks (no toImageSync) and the destination stays visible at once.
        final dx = _jitterSign * 4 * (1 - v) * (v < 0.5 ? 1 : -0.5);
        return Stack(
          fit: StackFit.expand,
          children: [
            Opacity(
              opacity: 0.45 + 0.55 * v,
              child: Transform.translate(offset: Offset(dx, 0), child: child),
            ),
            IgnorePointer(
              child: CustomPaint(
                painter: _ScanBarOverlayPainter(
                  progress: v,
                  barColor: c.primaryHot,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ScanBarOverlayPainter extends CustomPainter {
  _ScanBarOverlayPainter({required this.progress, required this.barColor});
  final double progress;
  final Color barColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final y = progress * size.height;
    final trail = Rect.fromLTWH(0, y - 28, size.width, 28);
    canvas.drawRect(
      trail,
      Paint()
        ..shader = ui.Gradient.linear(trail.topCenter, trail.bottomCenter, [
          barColor.withValues(alpha: 0),
          barColor.withValues(alpha: 0.14 * (1 - progress * 0.5)),
        ]),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, y, size.width, 2),
      Paint()..color = barColor.withValues(alpha: 0.8 * (1 - progress * 0.4)),
    );
  }

  @override
  bool shouldRepaint(_ScanBarOverlayPainter o) =>
      o.progress != progress || o.barColor != barColor;
}

/// RGB split (2..6 px) + 2..4 displaced slices (up to 12 px) + one-frame
/// brightness spike.
class GlitchPainter extends CustomPainter {
  GlitchPainter({
    required this.image,
    required this.seed,
    required this.strength,
    required this.pixelRatio,
    this.progress = 0.5,
    this.barColor = const Color(0xFFFFA000),
  });

  /// 0..1 through the transition; drives the scan bar.
  final double progress;
  final Color barColor;
  final ui.Image image;
  final int seed;
  final double strength;
  final double pixelRatio;

  static ColorFilter _channel(double r, double g, double b) =>
      ColorFilter.matrix(<double>[
        r, 0, 0, 0, 0, //
        0, g, 0, 0, 0, //
        0, 0, b, 0, 0, //
        0, 0, 0, 1, 0,
      ]);

  @override
  void paint(Canvas canvas, Size size) {
    final rng = math.Random(seed);
    final src = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final dst = Offset.zero & size;
    final split = (2 + rng.nextDouble() * 4) * strength;

    void drawSplit(Rect clip, double dx) {
      canvas.save();
      canvas.clipRect(clip);
      canvas.drawRect(clip, Paint()..color = const Color(0xFF000000));
      final add = Paint()..blendMode = BlendMode.plus;
      canvas.saveLayer(dst, Paint());
      canvas.drawImageRect(
        image,
        src,
        dst.shift(Offset(dx - split, 0)),
        add..colorFilter = _channel(1, 0, 0),
      );
      canvas.drawImageRect(
        image,
        src,
        dst.shift(Offset(dx, 0)),
        Paint()
          ..blendMode = BlendMode.plus
          ..colorFilter = _channel(0, 1, 0),
      );
      canvas.drawImageRect(
        image,
        src,
        dst.shift(Offset(dx + split, 0)),
        Paint()
          ..blendMode = BlendMode.plus
          ..colorFilter = _channel(0, 0, 1),
      );
      canvas.restore();
      canvas.restore();
    }

    drawSplit(dst, 0);
    final slices = 2 + rng.nextInt(3);
    for (var i = 0; i < slices; i++) {
      final y = rng.nextDouble() * size.height;
      final h = 6 + rng.nextDouble() * 40;
      final dx = (rng.nextDouble() * 2 - 1) * 12 * strength;
      drawSplit(Rect.fromLTWH(0, y, size.width, h), dx);
    }
    if (seed % 5 == 0) {
      canvas.drawRect(dst, Paint()..color = const Color(0x14FFFFFF));
    }
    // Scan bar: sweeps top to bottom across the whole transition, with a
    // soft trail above it (spec 15.7 sweep band, sped up).
    final y = progress * size.height;
    final trail = Rect.fromLTWH(0, y - 36, size.width, 36);
    canvas.drawRect(
      trail,
      Paint()
        ..shader = ui.Gradient.linear(trail.topCenter, trail.bottomCenter, [
          barColor.withValues(alpha: 0),
          barColor.withValues(alpha: 0.18),
        ]),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, y, size.width, 2),
      Paint()..color = barColor.withValues(alpha: 0.85),
    );
  }

  @override
  bool shouldRepaint(GlitchPainter o) =>
      o.image != image ||
      o.seed != seed ||
      o.strength != strength ||
      o.progress != progress;
}

/// Push transition for detail screens: the new page is revealed top to
/// bottom behind a bright scan bar, with a slight lift. Reduced motion:
/// a plain fade.
class ScanWipeTransition extends StatelessWidget {
  const ScanWipeTransition({
    super.key,
    required this.animation,
    required this.child,
  });
  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduced =
        HudEffects.of(context).reducedMotion ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (reduced) return FadeTransition(opacity: animation, child: child);
    final c = HudColors.of(context);
    final a = CurvedAnimation(parent: animation, curve: Motion.fastCurve);
    return AnimatedBuilder(
      animation: a,
      child: child,
      builder: (context, child) {
        final v = a.value;
        if (v >= 1) return child!;
        return Stack(
          fit: StackFit.expand,
          children: [
            ClipRect(
              child: Align(
                alignment: Alignment.topCenter,
                heightFactor: v,
                child: Transform.translate(
                  offset: Offset(0, 12 * (1 - v)),
                  child: child,
                ),
              ),
            ),
            IgnorePointer(
              child: LayoutBuilder(
                builder: (context, box) => Stack(
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: (box.maxHeight * v - 2).clamp(0, box.maxHeight),
                      height: 2,
                      child: ColoredBox(
                        color: c.primaryHot.withValues(alpha: 1 - v * 0.6),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// go_router page using [ScanWipeTransition].
class ScanWipePage<T> extends CustomTransitionPage<T> {
  ScanWipePage({super.key, required super.child})
    : super(
        transitionDuration: Motion.fast,
        reverseTransitionDuration: Motion.micro,
        transitionsBuilder: (context, animation, _, child) =>
            ScanWipeTransition(animation: animation, child: child),
      );
}
