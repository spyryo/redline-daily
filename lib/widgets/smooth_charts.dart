import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../theme/glow.dart';
import '../theme/motion.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

bool _still(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) == true;

/// Rounded progress bar that eases to each new value.
class SmoothBar extends StatelessWidget {
  const SmoothBar({
    super.key,
    required this.value,
    this.color,
    this.height = 10,
  });
  final double value;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    return Semantics(
      value: '${(value.clamp(0, 1) * 100).round()}%',
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
        duration: _still(context)
            ? Duration.zero
            : const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => CustomPaint(
          size: Size(double.infinity, height),
          painter: _BarPainter(
            v,
            color ?? c.primaryHot,
            c.dim.withValues(alpha: 0.28),
          ),
        ),
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.v, this.on, this.off);
  final double v;
  final Color on, off;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Radius.circular(size.height / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, r),
      Paint()..color = off,
    );
    if (v <= 0) return;
    final w = math.max(size.height, size.width * v);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, w, size.height), r),
      Paint()..color = on,
    );
  }

  @override
  bool shouldRepaint(_BarPainter o) => o.v != v || o.on != on || o.off != off;
}

/// One bar per day with its value above it. An empty day reads 0.
class DayBars extends StatelessWidget {
  const DayBars({
    super.key,
    required this.values,
    required this.labels,
    required this.format,
    this.highlight,
    this.height = 96,
    this.max,
  });
  final List<double> values;
  final List<String> labels;
  final String Function(double) format;
  final int? highlight;
  final double height;
  final double? max;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final top = math.max(
      max ?? values.fold<double>(0, (a, b) => math.max(a, b)),
      0.001,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final (i, v) in values.indexed)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: HudText(
                      format(v),
                      style: t.caption,
                      color: v > 0 ? c.text : c.dim,
                    ),
                  ),
                  const SizedBox(height: Sp.s1),
                  SizedBox(
                    height: height,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: (v / top).clamp(0.0, 1.0)),
                        duration: _still(context)
                            ? Duration.zero
                            : Duration(milliseconds: 450 + i * 50),
                        curve: Curves.easeOutCubic,
                        builder: (_, f, _) => Container(
                          width: 26,
                          height: math.max(4, height * f),
                          decoration: BoxDecoration(
                            color: v <= 0
                                ? c.dim.withValues(alpha: 0.35)
                                : i == highlight
                                ? c.live
                                : c.primaryHot,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: Sp.s1),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: HudText(
                      labels[i],
                      style: t.caption,
                      color: i == highlight ? c.live : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// A smooth curve through [pts] that never overshoots them (monotone
/// cubic), so a streak of 0 stays on the floor.
Path smoothPath(List<Offset> pts) {
  final p = Path();
  if (pts.isEmpty) return p;
  p.moveTo(pts.first.dx, pts.first.dy);
  final n = pts.length;
  if (n == 1) return p;
  final d = [
    for (var i = 0; i < n - 1; i++)
      (pts[i + 1].dy - pts[i].dy) / (pts[i + 1].dx - pts[i].dx),
  ];
  final m = List<double>.filled(n, 0);
  m[0] = d.first;
  m[n - 1] = d.last;
  for (var i = 1; i < n - 1; i++) {
    m[i] = d[i - 1] * d[i] <= 0 ? 0 : 2 * d[i - 1] * d[i] / (d[i - 1] + d[i]);
  }
  for (var i = 0; i < n - 1; i++) {
    final h = (pts[i + 1].dx - pts[i].dx) / 3;
    p.cubicTo(
      pts[i].dx + h,
      pts[i].dy + m[i] * h,
      pts[i + 1].dx - h,
      pts[i + 1].dy - m[i + 1] * h,
      pts[i + 1].dx,
      pts[i + 1].dy,
    );
  }
  return p;
}

/// Line with a soft fill, drawn in from the left. Touch or hover to read a
/// day's value; otherwise the newest value is marked.
class SmoothCurve extends StatefulWidget {
  const SmoothCurve({
    super.key,
    required this.values,
    required this.labels,
    required this.format,
    this.color,
    this.height = 160,
    this.min = 0,
    this.max,
  });

  /// Bottom of the chart.
  final double min;
  final List<double> values;
  final List<String> labels;
  final String Function(double) format;
  final Color? color;
  final double height;
  final double? max;

  @override
  State<SmoothCurve> createState() => _SmoothCurveState();
}

class _SmoothCurveState extends State<SmoothCurve>
    with SingleTickerProviderStateMixin {
  late final _a = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  int? _at;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_still(context)) {
      _a.value = 1;
    } else if (_a.isDismissed) {
      _a.forward();
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  void _pick(double x, double w) {
    final n = widget.values.length;
    if (n == 0 || w <= 0) return;
    final i = (x / w * (n - 1)).round().clamp(0, n - 1);
    if (i != _at) setState(() => _at = i);
  }

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final n = widget.values.length;
    if (n == 0) return const SizedBox.shrink();
    final i = (_at ?? n - 1).clamp(0, n - 1);
    final peak = widget.values.fold<double>(0, (a, b) => math.max(a, b));
    final col = widget.color ?? c.live;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            HudText(widget.format(widget.values[i]), style: t.h2, color: col),
            const SizedBox(width: Sp.s3),
            Expanded(child: HudText(widget.labels[i], style: t.caption)),
          ],
        ),
        const SizedBox(height: Sp.s2),
        LayoutBuilder(
          builder: (context, box) => MouseRegion(
            onHover: (e) => _pick(e.localPosition.dx, box.maxWidth),
            onExit: (_) => setState(() => _at = null),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _pick(d.localPosition.dx, box.maxWidth),
              onHorizontalDragUpdate: (d) =>
                  _pick(d.localPosition.dx, box.maxWidth),
              child: Semantics(
                label:
                    '${widget.labels.first} - ${widget.labels.last}, '
                    '${widget.format(widget.values.last)}',
                child: RepaintBoundary(
                  child: CustomPaint(
                    size: Size(box.maxWidth, widget.height),
                    painter: _CurvePainter(
                      widget.values,
                      widget.min,
                      math.max(widget.max ?? peak * 1.15, widget.min + 1),
                      i,
                      col,
                      c.dim.withValues(alpha: 0.25),
                      CurvedAnimation(parent: _a, curve: Motion.slowCurve),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: Sp.s1),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            HudText(widget.labels.first, style: t.caption),
            HudText(widget.labels.last, style: t.caption),
          ],
        ),
      ],
    );
  }
}

class _CurvePainter extends CustomPainter {
  _CurvePainter(this.v, this.min, this.max, this.at, this.color, this.grid, this.draw)
    : super(repaint: draw);
  final List<double> v;
  final double min, max;
  final int at;
  final Color color, grid;
  final Animation<double> draw;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 7.0;
    final h = size.height - pad * 2, w = size.width - pad * 2;
    final line = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = pad + h * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
    final pts = [
      for (final (i, x) in v.indexed)
        Offset(
          pad + (v.length == 1 ? w : w * i / (v.length - 1)),
          pad + h * (1 - ((x - min) / (max - min)).clamp(0.0, 1.0)),
        ),
    ];
    final curve = smoothPath(pts);
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * draw.value, size.height));
    if (pts.length > 1) {
      final fill = Path.from(curve)
        ..lineTo(pts.last.dx, pad + h)
        ..lineTo(pts.first.dx, pad + h)
        ..close();
      canvas.drawPath(
        fill,
        Paint()
          ..shader = ui.Gradient.linear(Offset.zero, Offset(0, size.height), [
            color.withValues(alpha: 0.38),
            color.withValues(alpha: 0),
          ]),
      );
    }
    canvas.drawPath(
      curve,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
    canvas.drawCircle(pts[at], 6, Paint()..color = color);
    canvas.drawCircle(pts[at], 2.5, Paint()..color = const Color(0xFFFFFFFF));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CurvePainter o) =>
      o.v != v || o.at != at || o.min != min ||
      o.max != max ||
      o.color != color;
}
