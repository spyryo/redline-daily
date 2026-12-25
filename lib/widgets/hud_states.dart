import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../l10n/strings.dart';
import '../render3d/model_view.dart';
import '../theme/crt_settings.dart';
import '../theme/glow.dart';
import '../theme/motion.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'hud_button.dart';

bool _reduced(BuildContext context) =>
    HudEffects.of(context).reducedMotion ||
    (MediaQuery.maybeDisableAnimationsOf(context) ?? false);

/// Fades and lifts its child in once, [delay] after mounting. Reduced
/// motion shows it at once.
class _Reveal extends StatefulWidget {
  const _Reveal({required this.child, this.delay = Duration.zero});
  final Widget child;
  final Duration delay;

  @override
  State<_Reveal> createState() => _RevealState();
}

class _RevealState extends State<_Reveal> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: Motion.slow);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reduced(context)) {
      _c.value = 1;
    } else if (_c.value == 0 && !_c.isAnimating) {
      Future<void>.delayed(widget.delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = CurvedAnimation(parent: _c, curve: Motion.normalCurve);
    return FadeTransition(
      opacity: a,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 0.15),
          end: Offset.zero,
        ).animate(a),
        child: widget.child,
      ),
    );
  }
}

/// Low-poly backdrop for empty states: a faceted ground plate with shards
/// that orbit and bob around the model, and a scope ring that pulses.
class LowPolyScene extends StatefulWidget {
  const LowPolyScene({
    super.key,
    required this.model,
    this.size = 120,
    this.alarm = false,
  });
  final String model;
  final double size;

  /// Red shards for error scenes.
  final bool alarm;

  @override
  State<LowPolyScene> createState() => _LowPolySceneState();
}

class _LowPolySceneState extends State<LowPolyScene>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reduced(context)) {
      _c.stop();
      _c.value = 0.15;
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final accent = widget.alarm ? c.alarm : c.primary;
    final box = widget.size * 1.7;
    return ExcludeSemantics(
      child: SizedBox(
        width: box,
        height: box * 0.9,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _ShardPainter(
                    t: _c,
                    accent: accent,
                    hot: widget.alarm ? c.alarm : c.primaryHot,
                    dim: c.dim,
                  ),
                ),
              ),
            ),
            ModelView(
              widget.model,
              color: accent,
              size: widget.size,
              spin: !_reduced(context),
              interactive: false,
            ),
          ],
        ),
      ),
    );
  }
}

class _ShardPainter extends CustomPainter {
  _ShardPainter({
    required this.t,
    required this.accent,
    required this.hot,
    required this.dim,
  }) : super(repaint: t);
  final Animation<double> t;
  final Color accent, hot, dim;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2, cy = size.height / 2;
    final r = size.shortestSide * 0.42;
    final phase = t.value * 2 * math.pi;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    // Faceted ground plate: a flattened hexagon split into triangles.
    final gy = cy + r * 0.62;
    final plate = [
      for (var i = 0; i < 6; i++)
        Offset(
          cx + math.cos(i * math.pi / 3) * r * 0.9,
          gy + math.sin(i * math.pi / 3) * r * 0.18,
        ),
    ];
    final centre = Offset(cx, gy);
    for (var i = 0; i < 6; i++) {
      final a = plate[i], b = plate[(i + 1) % 6];
      final path = Path()
        ..moveTo(centre.dx, centre.dy)
        ..lineTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..close();
      canvas.drawPath(
        path,
        Paint()..color = accent.withValues(alpha: 0.05 + 0.04 * (i % 3)),
      );
      canvas.drawPath(path, line..color = dim.withValues(alpha: 0.6));
    }

    // Pulsing scope ring on the plate.
    final pulse = (t.value * 2) % 1;
    canvas.drawOval(
      Rect.fromCenter(
        center: centre,
        width: r * 1.8 * (0.4 + 0.6 * pulse),
        height: r * 0.36 * (0.4 + 0.6 * pulse),
      ),
      line..color = accent.withValues(alpha: 0.5 * (1 - pulse)),
    );

    // Orbiting shards: small triangles that bob and turn.
    for (var i = 0; i < 7; i++) {
      final a = phase + i * 2 * math.pi / 7;
      final rr = r * (0.82 + 0.1 * math.sin(phase * 2 + i));
      final p = Offset(
        cx + math.cos(a) * rr,
        cy + math.sin(a) * rr * 0.45 + math.sin(phase * 3 + i) * 4,
      );
      final s = 3.0 + (i % 3) * 2.0;
      final spin = phase * (i.isEven ? 1 : -1) + i;
      final tri = Path();
      for (var k = 0; k < 3; k++) {
        final ka = spin + k * 2 * math.pi / 3;
        final v = p + Offset(math.cos(ka) * s, math.sin(ka) * s);
        k == 0 ? tri.moveTo(v.dx, v.dy) : tri.lineTo(v.dx, v.dy);
      }
      tri.close();
      // Shards behind the model (upper half of the orbit) are dimmer.
      final front = math.sin(a) > 0;
      final col = i == 0 ? hot : accent;
      canvas.drawPath(
        tri,
        Paint()..color = col.withValues(alpha: front ? 0.9 : 0.35),
      );
    }
  }

  @override
  bool shouldRepaint(_ShardPainter old) =>
      old.accent != accent || old.hot != hot || old.dim != dim;
}

/// Shared empty state: an animated low-poly scene, a headline, an optional
/// hint and an optional call-to-action. Announced as one unit.
///
/// [compact] is the in-panel variant (smaller scene, no centring).
class HudEmptyState extends StatelessWidget {
  const HudEmptyState({
    super.key,
    required this.text,
    this.hint,
    this.model = 'skull',
    this.action,
    this.compact = false,
  });
  final String text;
  final String? hint;
  final String model;
  final Widget? action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = HudType.of(context);
    final column = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Reveal(
          child: LowPolyScene(model: model, size: compact ? 72 : 110),
        ),
        SizedBox(height: compact ? Sp.s2 : Sp.s3),
        _Reveal(
          delay: const Duration(milliseconds: 80),
          child: Semantics(
            liveRegion: true,
            child: HudText(
              text,
              style: compact ? t.label : t.h2,
              textAlign: TextAlign.center,
            ),
          ),
        ),
        if (hint != null) ...[
          const SizedBox(height: Sp.s2),
          _Reveal(
            delay: const Duration(milliseconds: 140),
            child: HudText(
              hint!,
              style: t.caption,
              textAlign: TextAlign.center,
            ),
          ),
        ],
        if (action != null) ...[
          SizedBox(height: compact ? Sp.s3 : Sp.s4),
          _Reveal(delay: const Duration(milliseconds: 200), child: action!),
        ],
      ],
    );
    if (compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Sp.s3),
        child: Center(child: column),
      );
    }
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Sp.s5),
        child: column,
      ),
    );
  }
}

/// Shared error state: alarm headline, a plain explanation, RETRY and a
/// DETAILS toggle that shows the technical error. Red is the alarm colour.
class HudErrorState extends StatefulWidget {
  const HudErrorState({
    super.key,
    required this.onRetry,
    this.detail,
    this.title = S.errLoadTitle,
    this.body = S.errLoadBody,
    this.compact = false,
  });
  final VoidCallback onRetry;
  final Object? detail;
  final String title, body;
  final bool compact;

  @override
  State<HudErrorState> createState() => _HudErrorStateState();
}

class _HudErrorStateState extends State<HudErrorState> {
  bool _open = false;

  /// The DETAILS box. Reduced motion shows it without the size animation.
  Widget _detailsBox(BuildContext context, String? detail) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final Widget child = _open && detail != null
        ? Padding(
            padding: const EdgeInsets.only(top: Sp.s3),
            child: Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxWidth: 560),
              padding: const EdgeInsets.all(Sp.s3),
              decoration: BoxDecoration(
                color: c.surface,
                border: Border.all(color: c.alarm.withValues(alpha: 0.6)),
              ),
              child: HudText(
                detail,
                style: t.caption,
                upper: false,
                maxLines: 12,
              ),
            ),
          )
        : const SizedBox(width: double.infinity);
    if (_reduced(context)) return child;
    return AnimatedSize(
      duration: Motion.normal,
      curve: Motion.fastCurve,
      alignment: Alignment.topCenter,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final detail = widget.detail?.toString();
    final column = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!widget.compact)
          const _Reveal(
            child: LowPolyScene(model: 'skull', size: 90, alarm: true),
          ),
        const SizedBox(height: Sp.s3),
        Semantics(
          liveRegion: true,
          child: HudText(
            '[!] ${widget.title}',
            style: widget.compact ? t.label : t.h1,
            color: c.alarm,
            glow: GlowLevel.g2,
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: Sp.s2),
        HudText(widget.body, style: t.body, textAlign: TextAlign.center),
        const SizedBox(height: Sp.s4),
        Wrap(
          spacing: Sp.s3,
          runSpacing: Sp.s3,
          alignment: WrapAlignment.center,
          children: [
            HudButton(label: S.retry, onPressed: widget.onRetry),
            if (detail != null)
              HudButton.secondary(
                label: _open ? S.hideDetails : S.showDetails,
                onPressed: () => setState(() => _open = !_open),
              ),
          ],
        ),
        _detailsBox(context, detail),
      ],
    );
    if (widget.compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Sp.s3),
        child: column,
      );
    }
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Sp.s5),
        child: column,
      ),
    );
  }
}
