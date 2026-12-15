import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../theme/crt_settings.dart';
import '../theme/glow.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'obj_mesh.dart';

enum RenderMode { lineArt, flat }

/// Projects and draws a [Mesh] (spec 2.4 / 17.4). Perspective camera on +Z,
/// painter's algorithm (far to near), two-sided.
/// * [RenderMode.lineArt]: each face filled with [fill], then its feature
///   edges stroked in [color] - near faces hide far lines.
/// * [RenderMode.flat]: one flat colour per face from 4 tones of [color],
///   lit from the top-left.
class MeshPainter extends CustomPainter {
  MeshPainter({
    required this.mesh,
    required this.yaw,
    required this.pitch,
    required this.mode,
    required this.color,
    required this.fill,
    this.strokeWidth = 1.5,
  });

  final Mesh mesh;
  final double yaw, pitch;
  final RenderMode mode;
  final Color color, fill;
  final double strokeWidth;

  static const _camera = 2.6;
  static final _light = const V3(-0.55, 0.7, 0.55).unit;

  /// Rotated vertex positions (Y then X rotation).
  List<V3> rotated() {
    final cy = math.cos(yaw), sy = math.sin(yaw);
    final cp = math.cos(pitch), sp = math.sin(pitch);
    return [
      for (final v in mesh.vertices)
        () {
          final x = v.x * cy + v.z * sy;
          final z0 = -v.x * sy + v.z * cy;
          return V3(x, v.y * cp - z0 * sp, v.y * sp + z0 * cp);
        }(),
    ];
  }

  /// Screen positions for rotated vertices in a box of [size].
  static List<Offset> project(List<V3> r, Size size) {
    // A unit model fills about 70% of the box at rest; perspective is mild.
    final s = math.min(size.width, size.height) * 0.7;
    final c = size.center(Offset.zero);
    return [
      for (final v in r)
        () {
          final k = s * (_camera - 0.5) / (_camera - v.z);
          return Offset(c.dx + v.x * k, c.dy - v.y * k);
        }(),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final r = rotated();
    final p = project(r, size);
    final t = mesh.triangles;
    final n = mesh.triangleCount;
    final depths = Float64List(n);
    for (var i = 0; i < n; i++) {
      depths[i] = r[t[i * 3]].z + r[t[i * 3 + 1]].z + r[t[i * 3 + 2]].z;
    }
    final order = List<int>.generate(n, (i) => i)
      ..sort((a, b) => depths[a].compareTo(depths[b])); // far first

    if (mode == RenderMode.flat) {
      final pos = Float32List(n * 6);
      final cols = Int32List(n * 3);
      final hsl = HSLColor.fromColor(color);
      var k = 0;
      for (final i in order) {
        final a = r[t[i * 3]], b = r[t[i * 3 + 1]], c = r[t[i * 3 + 2]];
        final nn = (b - a).cross(c - a).unit;
        // Two-sided light, quantised to 4 tones (flat shading, spec 17.1).
        final lum = (nn.dot(_light).abs() * 4).floor().clamp(0, 3) / 3;
        final col = hsl
            .withLightness(
              (hsl.lightness * (0.55 + 0.6 * lum)).clamp(0.0, 0.92),
            )
            .toColor()
            .toARGB32();
        for (var j = 0; j < 3; j++) {
          final q = p[t[i * 3 + j]];
          pos[k * 6 + j * 2] = q.dx;
          pos[k * 6 + j * 2 + 1] = q.dy;
          cols[k * 3 + j] = col;
        }
        k++;
      }
      canvas.drawVertices(
        ui.Vertices.raw(ui.VertexMode.triangles, pos, colors: cols),
        BlendMode.dst,
        Paint(),
      );
      return;
    }

    final fillPaint = Paint()..color = fill;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeJoin = StrokeJoin.miter
      ..color = color;
    for (final i in order) {
      final a = p[t[i * 3]], b = p[t[i * 3 + 1]], c = p[t[i * 3 + 2]];
      final tri = Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(c.dx, c.dy)
        ..close();
      canvas.drawPath(tri, fillPaint);
      final m = mesh.edges[i];
      if (m == 0) continue;
      final e = Path();
      if (m & 1 != 0) {
        e
          ..moveTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy);
      }
      if (m & 2 != 0) {
        e
          ..moveTo(b.dx, b.dy)
          ..lineTo(c.dx, c.dy);
      }
      if (m & 4 != 0) {
        e
          ..moveTo(c.dx, c.dy)
          ..lineTo(a.dx, a.dy);
      }
      canvas.drawPath(e, line);
    }
  }

  @override
  bool shouldRepaint(MeshPainter o) =>
      o.mesh != mesh ||
      o.yaw != yaw ||
      o.pitch != pitch ||
      o.mode != mode ||
      o.color != color ||
      o.fill != fill;
}

/// A rotating low-poly model (spec 17.4): 20 degrees per second about Y,
/// a mouse-parallax tilt on desktop and drag-to-spin on touch. Rotation
/// pauses off-screen (TickerMode) and while the app is in the background;
/// reduced motion shows a still three-quarter view. Dark mode draws CRT line
/// art with glow, light mode flat shading.
class ModelView extends StatefulWidget {
  const ModelView(
    this.model, {
    super.key,
    required this.color,
    this.size = 120,
    this.glow = GlowLevel.g2,
    this.spin = true,
    this.interactive = true,
    this.semanticLabel,
  });

  /// File name without extension in `assets/models/`.
  final String model;
  final Color color;
  final double size;
  final GlowLevel glow;
  final bool spin;
  final bool interactive;
  final String? semanticLabel;

  @override
  State<ModelView> createState() => _ModelViewState();
}

class _ModelViewState extends State<ModelView>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _degPerSec = 20.0;
  static const _frameIntervalUs = 33333; // ~30 fps cap for low CPU/GPU cost
  Mesh? _mesh;
  late final Ticker _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;
  double _yaw = 0.6;
  static const _pitch = 0.18;
  double _tiltX = 0, _tiltY = 0; // parallax targets
  double _curTiltX = 0, _curTiltY = 0;
  double _dragVel = 0;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _mesh = Mesh.cached(widget.model);
    if (_mesh == null) _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(ModelView old) {
    super.didUpdateWidget(old);
    if (old.model != widget.model) {
      _mesh = Mesh.cached(widget.model);
      if (_mesh == null) _load();
    }
    _sync();
  }

  Future<void> _load() async {
    try {
      final m = await Mesh.asset(widget.model);
      if (mounted) {
        setState(() => _mesh = m);
        _sync();
      }
    } catch (e) {
      debugPrint('[3d] ${widget.model}: $e');
    }
  }

  bool get _reduced => HudEffects.of(context).reducedMotion;

  void _sync() {
    if (!mounted) return;
    final run = widget.spin && !_reduced && _foreground && _mesh != null;
    if (run && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    } else if (!run && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _onTick(Duration d) {
    if (_last == Duration.zero) {
      _last = d;
      return;
    }
    final elapsedUs = (d - _last).inMicroseconds;
    if (elapsedUs < _frameIntervalUs) return;
    final dt = elapsedUs / 1e6;
    _last = d;
    setState(() {
      _yaw += (_degPerSec * math.pi / 180 + _dragVel) * dt;
      _dragVel *= math.pow(0.05, dt).toDouble(); // drag momentum decays
      _curTiltX += (_tiltX - _curTiltX) * math.min(1, dt * 6);
      _curTiltY += (_tiltY - _curTiltY) * math.min(1, dt * 6);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final mesh = _mesh;
    if (mesh == null) return SizedBox.square(dimension: widget.size);
    final dark = c.isDark;
    Widget paint = CustomPaint(
      size: Size.square(widget.size),
      painter: MeshPainter(
        mesh: mesh,
        yaw: _yaw + _curTiltX * 0.35,
        pitch: _pitch + _curTiltY * 0.25,
        mode: dark ? RenderMode.lineArt : RenderMode.flat,
        color: widget.color,
        fill: dark ? c.bg : c.surface,
        strokeWidth: widget.size > 140 ? 1.8 : 1.4,
      ),
    );
    if (dark) {
      paint = Glow(
        level: widget.glow,
        child: RepaintBoundary(child: paint),
      );
    }
    if (widget.interactive) {
      paint = MouseRegion(
        onHover: (e) {
          _tiltX = (e.localPosition.dx / widget.size - 0.5) * 2;
          _tiltY = (e.localPosition.dy / widget.size - 0.5) * 2;
          if (!_ticker.isActive && !_reduced) setState(() {});
        },
        onExit: (_) => _tiltX = _tiltY = 0,
        child: GestureDetector(
          onHorizontalDragUpdate: (d) => setState(() {
            _yaw += d.delta.dx / widget.size * math.pi;
          }),
          onHorizontalDragEnd: (d) =>
              _dragVel = (d.primaryVelocity ?? 0) / widget.size * 0.8,
          child: paint,
        ),
      );
    }
    return Semantics(
      label: widget.semanticLabel,
      image: true,
      child: ExcludeSemantics(child: paint),
    );
  }
}
