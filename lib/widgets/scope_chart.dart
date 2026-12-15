import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../domain/dates.dart';
import '../theme/chamfer.dart';
import '../theme/glow.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

enum ChartKind { line, bar }

class ChartSeries {
  const ChartSeries(this.label, this.color, this.values);
  final String label;
  final Color color;

  /// One value per x slot; null = no data.
  final List<double?> values;
}

/// A horizontal reference band (e.g. rank thresholds).
class ChartBand {
  const ChartBand(this.value, this.label, this.color);
  final double value;
  final String label;
  final Color color;
}

/// Scope-style chart (spec 8 / 16.7): crosshair `+` graticule in green at
/// 20%, an orange axis with ruler ticks, glowing traces, and a readout box
/// with a vertical hairline cursor on hover (desktop) or drag (phone).
/// Traces draw in over 400 ms.
class ScopeChart extends StatefulWidget {
  const ScopeChart({
    super.key,
    required this.series,
    required this.xLabels,
    this.kind = ChartKind.line,
    this.yMax,
    this.bands = const [],
    this.format,
    this.height = 200,
  });

  final List<ChartSeries> series;
  final List<String> xLabels;
  final ChartKind kind;
  final double? yMax;
  final List<ChartBand> bands;
  final String Function(double)? format;
  final double height;

  @override
  State<ScopeChart> createState() => _ScopeChartState();
}

class _ScopeChartState extends State<ScopeChart>
    with SingleTickerProviderStateMixin {
  // Long enough to read as the trace being drawn left to right.
  late final AnimationController _draw = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  int? _cursor;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_draw.value == 0) {
      final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      reduce ? _draw.value = 1 : _draw.forward();
    }
  }

  @override
  void dispose() {
    _draw.dispose();
    super.dispose();
  }

  int get _n => widget.xLabels.length;

  double get _max {
    if (widget.yMax != null) return widget.yMax!;
    var m = 0.0;
    for (final s in widget.series) {
      for (final v in s.values) {
        if (v != null && v > m) m = v;
      }
    }
    return m <= 0 ? 1 : m * 1.15;
  }

  void _hover(Offset local, double width) {
    if (_n == 0) return;
    const left = _ChartPainter.leftPad;
    final w = width - left - _ChartPainter.rightPad;
    final i = (((local.dx - left) / w) * _n).floor().clamp(0, _n - 1);
    if (i != _cursor) setState(() => _cursor = i);
  }

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final fmt = widget.format ?? (v) => v.toStringAsFixed(0);
    return LayoutBuilder(
      builder: (context, box) {
        final chart = AnimatedBuilder(
          animation: _draw,
          builder: (context, _) => CustomPaint(
            size: Size(box.maxWidth, widget.height),
            painter: _ChartPainter(
              series: widget.series,
              xLabels: widget.xLabels,
              kind: widget.kind,
              max: _max,
              bands: widget.bands,
              grid: c.isDark
                  ? c.live.withValues(alpha: 0.2)
                  : c.text.withValues(alpha: 0.15),
              axis: c.primary,
              labelStyle: t.caption.style,
              progress: Curves.easeInOutCubic.transform(_draw.value),
              cursor: _cursor,
              glow: effectiveGlow(context, GlowLevel.g1),
              fmt: fmt,
            ),
          ),
        );
        Widget? readout;
        if (_cursor != null && _n > 0) {
          final i = _cursor!;
          readout = Positioned(
            top: 4,
            right: 4,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Sp.s2,
                  vertical: Sp.s1,
                ),
                decoration: ShapeDecoration(
                  color: c.surface,
                  shape: ChamferedBorder(
                    cut: 4,
                    corners: Corners.topLeftOnly,
                    side: BorderSide(color: c.title, width: Stroke.hairline),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    HudText(
                      widget.xLabels[i],
                      style: t.caption,
                      color: c.title,
                    ),
                    for (final s in widget.series)
                      HudText(
                        '${s.label} ${i < s.values.length && s.values[i] != null ? fmt(s.values[i]!) : '--'}',
                        style: t.caption,
                        color: s.color,
                      ),
                  ],
                ),
              ),
            ),
          );
        }
        return MouseRegion(
          onHover: (e) => _hover(e.localPosition, box.maxWidth),
          onExit: (_) => setState(() => _cursor = null),
          child: GestureDetector(
            onHorizontalDragUpdate: (d) =>
                _hover(d.localPosition, box.maxWidth),
            onTapDown: (d) => _hover(d.localPosition, box.maxWidth),
            child: Semantics(
              label: [for (final s in widget.series) s.label].join(', '),
              child: SizedBox(
                height: widget.height,
                child: Stack(children: [chart, ?readout]),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.series,
    required this.xLabels,
    required this.kind,
    required this.max,
    required this.bands,
    required this.grid,
    required this.axis,
    required this.labelStyle,
    required this.progress,
    required this.cursor,
    required this.glow,
    required this.fmt,
  });

  static const leftPad = 40.0, rightPad = 8.0, bottomPad = 20.0, topPad = 8.0;

  final List<ChartSeries> series;
  final List<String> xLabels;
  final ChartKind kind;
  final double max;
  final List<ChartBand> bands;
  final Color grid, axis;
  final TextStyle labelStyle;
  final double progress;
  final int? cursor;
  final GlowLevel glow;
  final String Function(double) fmt;

  void _text(
    Canvas canvas,
    String s,
    Offset at, {
    Color? color,
    bool right = false,
    bool center = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: labelStyle.copyWith(color: color ?? axis, fontSize: 10),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    var o = at;
    if (right) o = o - Offset(tp.width, 0);
    if (center) o = o - Offset(tp.width / 2, 0);
    tp.paint(canvas, o);
    tp.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final plot = Rect.fromLTRB(
      leftPad,
      topPad,
      size.width - rightPad,
      size.height - bottomPad,
    );
    final n = xLabels.length;
    if (n == 0 || plot.width <= 0) return;
    final slot = plot.width / n;
    double y(double v) => plot.bottom - (v / max).clamp(0.0, 1.0) * plot.height;
    double x(int i) => plot.left + slot * (i + 0.5);

    // Graticule: small + crosses.
    final gp = Paint()
      ..color = grid
      ..strokeWidth = 1;
    const rows = 4;
    final cols = math.min(n, 12);
    for (var r = 0; r <= rows; r++) {
      final yy = plot.top + plot.height * r / rows;
      for (var cc = 0; cc <= cols; cc++) {
        final xx = plot.left + plot.width * cc / cols;
        canvas.drawLine(Offset(xx - 3, yy), Offset(xx + 3, yy), gp);
        canvas.drawLine(Offset(xx, yy - 3), Offset(xx, yy + 3), gp);
      }
      _text(
        canvas,
        fmt(max * (rows - r) / rows),
        Offset(leftPad - 6, yy - 6),
        right: true,
      );
    }

    // Bands.
    for (final b in bands) {
      final yy = y(b.value);
      final bp = Paint()
        ..color = b.color.withValues(alpha: 0.5)
        ..strokeWidth = 1;
      for (double xx = plot.left; xx < plot.right; xx += 8) {
        canvas.drawLine(Offset(xx, yy), Offset(xx + 4, yy), bp);
      }
      _text(
        canvas,
        b.label,
        Offset(plot.right - 2, yy - 12),
        color: b.color,
        right: true,
      );
    }

    // Axes with ruler ticks.
    final ap = Paint()
      ..color = axis
      ..strokeWidth = 1.5;
    canvas.drawLine(plot.bottomLeft, plot.bottomRight, ap);
    canvas.drawLine(plot.bottomLeft, plot.topLeft, ap);
    final tick = Paint()
      ..color = axis.withValues(alpha: 0.7)
      ..strokeWidth = 1;
    for (var i = 0; i <= n; i++) {
      final xx = plot.left + slot * i;
      canvas.drawLine(
        Offset(xx, plot.bottom),
        Offset(xx, plot.bottom + (i % 5 == 0 ? 6 : 3)),
        tick,
      );
    }
    final every = (n / 8).ceil().clamp(1, 1000);
    for (var i = 0; i < n; i += every) {
      _text(canvas, xLabels[i], Offset(x(i), plot.bottom + 6), center: true);
    }

    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(
        plot.left,
        0,
        plot.left + plot.width * progress,
        size.height,
      ),
    );
    final barW = kind == ChartKind.bar
        ? (slot * 0.7 / series.length).clamp(2.0, 28.0)
        : 0.0;
    for (var si = 0; si < series.length; si++) {
      final s = series[si];
      if (kind == ChartKind.bar) {
        final fill = Paint()..color = s.color.withValues(alpha: 0.85);
        for (var i = 0; i < math.min(n, s.values.length); i++) {
          final v = s.values[i];
          if (v == null || v <= 0) continue;
          final cx = x(i) - barW * series.length / 2 + barW * si;
          final r = Rect.fromLTRB(cx + 1, y(v), cx + barW - 1, plot.bottom);
          if (glow != GlowLevel.none) {
            canvas.drawRect(
              r,
              Paint()
                ..color = s.color.withValues(alpha: 0.35)
                ..maskFilter = MaskFilter.blur(
                  BlurStyle.normal,
                  kGlowSpec[glow]!.$1,
                ),
            );
          }
          canvas.drawRect(r, fill);
        }
      } else {
        final path = Path();
        var started = false;
        for (var i = 0; i < math.min(n, s.values.length); i++) {
          final v = s.values[i];
          if (v == null) {
            started = false;
            continue;
          }
          final p = Offset(x(i), y(v));
          if (!started) {
            path.moveTo(p.dx, p.dy);
            started = true;
          } else {
            path.lineTo(p.dx, p.dy);
          }
          canvas.drawRect(
            Rect.fromCenter(center: p, width: 4, height: 4),
            Paint()..color = s.color,
          );
        }
        if (glow != GlowLevel.none) {
          canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3
              ..color = s.color.withValues(alpha: 0.4)
              ..maskFilter = MaskFilter.blur(
                BlurStyle.normal,
                kGlowSpec[glow]!.$1 + 1,
              ),
          );
        }
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = si == 0 ? 2 : 1.5
            ..strokeJoin = StrokeJoin.miter
            ..color = si == 0 ? s.color : s.color.withValues(alpha: 0.6),
        );
      }
    }
    canvas.restore();

    if (cursor != null && cursor! < n) {
      final xx = x(cursor!);
      canvas.drawLine(
        Offset(xx, plot.top),
        Offset(xx, plot.bottom),
        Paint()
          ..color = axis
          ..strokeWidth = 1,
      );
    }
  }

  @override
  bool shouldRepaint(_ChartPainter o) =>
      o.progress != progress ||
      o.cursor != cursor ||
      o.series != series ||
      o.max != max ||
      o.grid != grid ||
      o.glow != glow;
}

/// GitHub-style heatmap over [weeks] weeks ending with the week of [today]
/// (spec 8). Cells shade from empty to full by the day's 0..1 ratio.
class YearHeatmap extends StatelessWidget {
  const YearHeatmap({
    super.key,
    required this.today,
    required this.ratio,
    required this.weekStart,
    required this.color,
    this.weeks = 52,
  });

  final LocalDate today;
  final double? Function(LocalDate) ratio;
  final int weekStart, weeks;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final first = today.startOfWeek(weekStart).addDays(-7 * (weeks - 1));
    return LayoutBuilder(
      builder: (context, box) {
        final cell = ((box.maxWidth - 2) / weeks).clamp(6.0, 16.0);
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          reverse: true,
          child: CustomPaint(
            size: Size(cell * weeks, cell * 7),
            painter: _HeatPainter(
              first,
              today,
              weeks,
              cell,
              ratio,
              color,
              c.dim,
            ),
          ),
        );
      },
    );
  }
}

class _HeatPainter extends CustomPainter {
  _HeatPainter(
    this.first,
    this.today,
    this.weeks,
    this.cell,
    this.ratio,
    this.color,
    this.empty,
  );
  final LocalDate first, today;
  final int weeks;
  final double cell;
  final double? Function(LocalDate) ratio;
  final Color color, empty;

  @override
  void paint(Canvas canvas, Size size) {
    for (var w = 0; w < weeks; w++) {
      for (var d = 0; d < 7; d++) {
        final day = first.addDays(w * 7 + d);
        if (day.isAfter(today)) continue;
        final r = Rect.fromLTWH(w * cell + 1, d * cell + 1, cell - 2, cell - 2);
        final v = ratio(day);
        if (v == null || v == 0) {
          canvas.drawRect(
            r,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1
              ..color = empty.withValues(alpha: v == null ? 0.25 : 0.6),
          );
        } else {
          canvas.drawRect(
            r,
            Paint()..color = color.withValues(alpha: 0.25 + 0.75 * v),
          );
        }
        if (day == today) {
          canvas.drawRect(
            r.inflate(0.5),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5
              ..color = color,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_HeatPainter o) => true;
}
