import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../theme/crt_settings.dart';
import '../theme/tokens.dart';

/// Per-intensity shader parameters (scan, grain, sweep, vignette, flicker).
const _params = <CrtIntensity, List<double>>{
  CrtIntensity.low: [0.10, 0.015, 0.00, 0.15, 0.000],
  CrtIntensity.medium: [0.16, 0.035, 0.03, 0.25, 0.006],
  CrtIntensity.full: [0.22, 0.050, 0.05, 0.32, 0.010],
};

/// Wraps the whole app and paints the CRT layer above it, ignoring pointer
/// events. Spec 4. Light mode: faint 3% scanlines only.
class CrtOverlay extends StatefulWidget {
  const CrtOverlay({super.key, required this.child});
  final Widget child;

  @override
  State<CrtOverlay> createState() => _CrtOverlayState();
}

class _CrtOverlayState extends State<CrtOverlay>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static ui.FragmentProgram? _program;
  static Future<ui.FragmentProgram>? _loading;
  ui.FragmentShader? _shader;
  late final Ticker _ticker = createTicker(_tick);
  final _time = ValueNotifier<double>(0);
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loading ??= ui.FragmentProgram.fromAsset(
      'assets/shaders/crt_overlay.frag',
    );
    _loading!
        .then((p) {
          _program = p;
          if (mounted) setState(() => _shader = p.fragmentShader());
        })
        .catchError((Object _) {
          /* overlay stays off if the shader fails */
        });
    if (_program != null) _shader = _program!.fragmentShader();
  }

  void _tick(Duration d) => _time.value = d.inMicroseconds / 1e6;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncTicker();
  }

  bool _animated = false;

  void _syncTicker() {
    final run = _animated && _foreground;
    if (run && !_ticker.isActive) _ticker.start();
    if (!run && _ticker.isActive) _ticker.stop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _time.dispose();
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final fx = HudEffects.of(context);
    final shader = _shader;
    List<double>? p;
    if (fx.crt != CrtIntensity.off) {
      p = c.isDark
          ? List.of(_params[fx.crt]!)
          : [0.03, 0, 0, 0, 0]; // light: faint scanlines only (spec 20)
      if (fx.reducedMotion) {
        p[1] = 0; // grain
        p[2] = 0; // sweep
        p[4] = 0; // flicker
      }
    }
    _animated = p != null && (p[1] > 0 || p[2] > 0 || p[4] > 0);
    _syncTicker();

    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (p != null && shader != null)
          IgnorePointer(
            child: ExcludeSemantics(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _CrtPainter(
                    shader: shader,
                    time: _time,
                    params: p,
                    dark: c.isDark ? const Color(0xFF000000) : c.text,
                    light: c.primary,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _CrtPainter extends CustomPainter {
  _CrtPainter({
    required this.shader,
    required this.time,
    required this.params,
    required this.dark,
    required this.light,
  }) : super(repaint: time);

  final ui.FragmentShader shader;
  final ValueNotifier<double> time;
  final List<double> params;
  final Color dark, light;

  @override
  void paint(Canvas canvas, Size size) {
    var i = 0;
    shader
      ..setFloat(i++, size.width)
      ..setFloat(i++, size.height)
      ..setFloat(i++, time.value);
    for (final v in params) {
      shader.setFloat(i++, v);
    }
    for (final col in [dark, light]) {
      shader
        ..setFloat(i++, col.r)
        ..setFloat(i++, col.g)
        ..setFloat(i++, col.b)
        ..setFloat(i++, 1);
    }
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_CrtPainter o) =>
      o.shader != shader ||
      !listEquals(o.params, params) ||
      o.dark != dark ||
      o.light != light;
}
