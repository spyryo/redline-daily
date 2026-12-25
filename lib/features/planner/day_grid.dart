import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../audio/sound_service.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/dates.dart';
import '../../domain/planner_logic.dart';
import '../../l10n/strings.dart';
import '../../theme/chamfer.dart';
import '../../theme/glow.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/hud_panel.dart';
import '../../widgets/paint_utils.dart';
import 'task_editor.dart';
import 'task_widgets.dart';

/// Day / grid (spec 16.4): 05:00-24:00 hour grid, auto-scrolled to now, a
/// green now-line, blocks coloured by priority. Blocks move by dragging
/// their body and resize from the bottom edge (desktop: drag; phone:
/// long-press then drag). Unscheduled tasks sit beside (desktop) or above
/// (phone) the grid and can be dragged onto it.
class DayGrid extends ConsumerStatefulWidget {
  const DayGrid({super.key, required this.day, required this.tasks});
  final LocalDate day;
  final List<PlannerTask> tasks;

  @override
  ConsumerState<DayGrid> createState() => _DayGridState();
}

class _DayGridState extends ConsumerState<DayGrid> {
  final _gridKey = GlobalKey();
  late final ScrollController _scroll;
  Timer? _clock;
  int _nowMinute = 0;

  double get _hourH => HudTheme.of(context).compact ? 56 : 64;
  double get _pxPerMin => _hourH / 60;
  static const _gutter = 52.0;

  int _currentMinute() {
    final n = ref.read(clockProvider).nowLocal();
    return n.hour * 60 + n.minute;
  }

  @override
  void initState() {
    super.initState();
    _nowMinute = _currentMinute();
    final hourH = 64.0;
    final target = ((_nowMinute - kGridStartMinute - 60) / 60 * hourH).clamp(
      0.0,
      1e9,
    );
    _scroll = ScrollController(initialScrollOffset: target);
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _nowMinute = _currentMinute());
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _drop(PlannerTask t, Offset global) {
    final box = _gridKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final local = box.globalToLocal(global);
    final minute = kGridStartMinute + local.dy / _pxPerMin;
    final len = (t.endMinute != null && t.startMinute != null)
        ? t.endMinute! - t.startMinute!
        : kDefaultBlockMinutes;
    final (s, e) = moveBlock(0, len, minute.round());
    SoundScope.of(context).play(Sfx.uiClick);
    moveTask(ref, t, date: widget.day, start: s, end: e);
  }

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final compact = HudTheme.of(context).compact;
    final today = ref.watch(clockProvider).today();
    final isToday = widget.day == today;
    final unscheduled =
        widget.tasks.where((x) => x.startMinute == null).toList()
          ..sort((a, b) => a.priority - b.priority);
    final blocks = layoutBlocks(widget.tasks);
    final height = (kGridEndMinute - kGridStartMinute) * _pxPerMin;

    final grid = LayoutBuilder(
      builder: (context, box) {
        final laneArea = box.maxWidth - _gutter - Sp.s2;
        return SingleChildScrollView(
          controller: _scroll,
          padding: EdgeInsets.only(bottom: bottomInset(context)),
          child: DragTarget<PlannerTask>(
            onAcceptWithDetails: (d) =>
                _drop(d.data, d.offset + const Offset(0, 12)),
            builder: (context, cand, _) => SizedBox(
              key: _gridKey,
              height: height,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _HourLines(
                        pxPerMin: _pxPerMin,
                        gutter: _gutter,
                        line: c.primary,
                        highlight: cand.isNotEmpty ? c.primaryHot : null,
                      ),
                    ),
                  ),
                  for (var h = kGridStartMinute ~/ 60; h < 24; h++)
                    Positioned(
                      left: 0,
                      top: (h * 60 - kGridStartMinute) * _pxPerMin + 2,
                      width: _gutter - 6,
                      child: HudText(
                        hhmm(h * 60),
                        style: t.caption,
                        color: c.primary.withValues(alpha: 0.7),
                        textAlign: TextAlign.right,
                      ),
                    ),
                  for (final b in blocks)
                    _Block(
                      key: ValueKey(b.task.id),
                      block: b,
                      left: _gutter + laneArea * b.lane / b.lanes,
                      width: laneArea / b.lanes - 3,
                      pxPerMin: _pxPerMin,
                    ),
                  if (isToday &&
                      _nowMinute >= kGridStartMinute &&
                      _nowMinute < kGridEndMinute)
                    Positioned(
                      left: _gutter - 5,
                      right: 0,
                      top: (_nowMinute - kGridStartMinute) * _pxPerMin - 5,
                      height: 10,
                      child: IgnorePointer(child: _NowLine(color: c.live)),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );

    final unscheduledPanel = HudPanel.flat(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          HudText(
            '${S.unscheduled} [${unscheduled.length.toString().padLeft(2, '0')}]',
            style: t.label,
            color: c.title,
          ),
          HudText(S.unscheduledHint, style: t.caption),
          const SizedBox(height: Sp.s2),
          if (compact)
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final x in unscheduled)
                    Padding(
                      padding: const EdgeInsets.only(right: Sp.s2),
                      child: _DragChip(task: x, longPress: true),
                    ),
                ],
              ),
            )
          else
            for (final x in unscheduled)
              Padding(
                padding: const EdgeInsets.only(bottom: Sp.s2),
                child: _DragChip(task: x, longPress: false),
              ),
        ],
      ),
    );

    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (unscheduled.isNotEmpty) unscheduledPanel,
          const SizedBox(height: Sp.s2),
          Expanded(child: grid),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 260,
          child: SingleChildScrollView(child: unscheduledPanel),
        ),
        const SizedBox(width: Sp.s4),
        Expanded(child: grid),
      ],
    );
  }
}

class _HourLines extends CustomPainter {
  _HourLines({
    required this.pxPerMin,
    required this.gutter,
    required this.line,
    this.highlight,
  });
  final double pxPerMin, gutter;
  final Color line;
  final Color? highlight;

  @override
  void paint(Canvas canvas, Size size) {
    final hour = Paint()
      ..strokeWidth = Stroke.hairline
      ..color = line.withValues(alpha: 0.35);
    final half = Paint()
      ..strokeWidth = Stroke.hairline
      ..color = line.withValues(alpha: 0.12);
    for (var m = kGridStartMinute; m <= kGridEndMinute; m += 30) {
      final y = (m - kGridStartMinute) * pxPerMin + 0.5;
      final isHour = m % 60 == 0;
      canvas.drawLine(
        Offset(isHour ? gutter - 6 : gutter, y),
        Offset(size.width, y),
        isHour ? hour : half,
      );
    }
    canvas.drawLine(Offset(gutter, 0), Offset(gutter, size.height), hour);
    if (highlight != null) {
      canvas.drawRect(
        Rect.fromLTWH(gutter, 0, size.width - gutter, size.height),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = Stroke.heavy
          ..color = highlight!,
      );
    }
  }

  @override
  bool shouldRepaint(_HourLines o) =>
      o.pxPerMin != pxPerMin || o.line != line || o.highlight != highlight;
}

class _NowLine extends StatelessWidget {
  const _NowLine({required this.color});
  final Color color;
  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _NowPainter(color, effectiveGlow(context, GlowLevel.g2)),
  );
}

class _NowPainter extends CustomPainter {
  _NowPainter(this.color, this.glow);
  final Color color;
  final GlowLevel glow;
  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final line = Path()
      ..moveTo(5, y)
      ..lineTo(size.width, y);
    strokeGlow(canvas, line, color, Stroke.normal, glow);
    final dot = Path()
      ..moveTo(5, y - 5)
      ..lineTo(10, y)
      ..lineTo(5, y + 5)
      ..lineTo(0, y)
      ..close();
    if (glow != GlowLevel.none) {
      canvas.drawPath(
        dot,
        Paint()
          ..color = color.withValues(alpha: 0.6)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
    }
    canvas.drawPath(dot, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_NowPainter o) => o.color != color || o.glow != glow;
}

/// Draggable unscheduled task chip.
class _DragChip extends StatelessWidget {
  const _DragChip({required this.task, required this.longPress});
  final PlannerTask task;
  final bool longPress;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final col = priorityColor(c, task.priority);
    Widget chip({double opacity = 1}) => Opacity(
      opacity: opacity,
      child: Container(
        constraints: const BoxConstraints(minHeight: 40, maxWidth: 240),
        decoration: ShapeDecoration(
          color: col.withValues(alpha: 0.18),
          shape: ChamferedBorder(
            cut: Chamfer.s,
            side: BorderSide(color: col, width: Stroke.normal),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: Sp.s3, vertical: Sp.s2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            HudText('P${task.priority}', style: t.caption, color: col),
            const SizedBox(width: Sp.s2),
            Flexible(
              child: HudText(
                task.title,
                style: t.caption,
                color: c.primary,
                upper: false,
                maxLines: 1,
              ),
            ),
          ],
        ),
      ),
    );
    final feedback = HudTheme(
      colors: c,
      compact: HudTheme.of(context).compact,
      child: DefaultTextStyle(
        style: DefaultTextStyle.of(context).style,
        child: chip(),
      ),
    );
    final child = GestureDetector(
      onTap: () => openTaskEditor(context, task: task),
      child: chip(),
    );
    return longPress
        ? LongPressDraggable<PlannerTask>(
            data: task,
            feedback: feedback,
            childWhenDragging: chip(opacity: 0.3),
            child: child,
          )
        : Draggable<PlannerTask>(
            data: task,
            feedback: feedback,
            childWhenDragging: chip(opacity: 0.3),
            child: child,
          );
  }
}

/// One scheduled block with move (body) and resize (bottom edge) drags.
class _Block extends ConsumerStatefulWidget {
  const _Block({
    super.key,
    required this.block,
    required this.left,
    required this.width,
    required this.pxPerMin,
  });
  final PlacedBlock block;
  final double left, width, pxPerMin;

  @override
  ConsumerState<_Block> createState() => _BlockState();
}

class _BlockState extends ConsumerState<_Block> {
  double _moveDy = 0, _resizeDy = 0;
  bool _active = false;

  int get _start => widget.block.start;
  int get _end => widget.block.end;

  (int, int) get _preview {
    if (_moveDy != 0) {
      return moveBlock(
        _start,
        _end,
        (_start + _moveDy / widget.pxPerMin).round(),
      );
    }
    if (_resizeDy != 0) {
      return (
        _start,
        resizeEnd(_start, (_end + _resizeDy / widget.pxPerMin).round()),
      );
    }
    return (_start, _end);
  }

  void _commit() {
    final (s, e) = _preview;
    setState(() {
      _moveDy = 0;
      _resizeDy = 0;
      _active = false;
    });
    if (s != _start || e != _end) {
      SoundScope.of(context).play(Sfx.uiClick);
      moveTask(ref, widget.block.task, start: s, end: e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final compact = HudTheme.of(context).compact;
    final task = widget.block.task;
    final col = priorityColor(c, task.priority);
    final (s, e) = _preview;
    final h = ((e - s) * widget.pxPerMin - 2).clamp(18.0, 1e6);

    final body = Opacity(
      opacity: task.done ? 0.5 : 1,
      child: CustomPaint(
        painter: ChamferFramePainter(
          fill: col.withValues(alpha: _active ? 0.32 : 0.2),
          frame: col,
          frameWidth: _active ? Stroke.heavy : Stroke.normal,
          cut: Chamfer.s,
          corners: Corners.signature,
          glow: _active ? effectiveGlow(context, GlowLevel.g2) : GlowLevel.none,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Sp.s2, 3, Sp.s2, 8),
          child: ClipRect(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HudText(
                  task.title,
                  style: t.caption,
                  color: task.done ? c.live : c.primary,
                  upper: false,
                  maxLines: h > 40 ? 2 : 1,
                ),
                if (h > 34)
                  HudText(
                    '${hhmm(s)}-${hhmm(e)}  P${task.priority}',
                    style: t.caption,
                    color: col,
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    // Bottom-edge resize handle.
    final handle = Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      height: compact ? 16 : 10,
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeRow,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragStart: compact
              ? null
              : (_) => setState(() => _active = true),
          onVerticalDragUpdate: compact
              ? null
              : (d) => setState(() => _resizeDy += d.delta.dy),
          onVerticalDragEnd: compact ? null : (_) => _commit(),
          onLongPressStart: compact
              ? (_) => setState(() => _active = true)
              : null,
          onLongPressMoveUpdate: compact
              ? (d) => setState(() => _resizeDy = d.offsetFromOrigin.dy)
              : null,
          onLongPressEnd: compact ? (_) => _commit() : null,
          child: Center(
            child: Container(
              width: 24,
              height: 2,
              color: col.withValues(alpha: 0.8),
            ),
          ),
        ),
      ),
    );

    return Positioned(
      left: widget.left,
      width: widget.width,
      top: (s - kGridStartMinute) * widget.pxPerMin + 1,
      height: h,
      child: Semantics(
        label: '${task.title} ${hhmm(s)}-${hhmm(e)}',
        button: true,
        child: Stack(
          fit: StackFit.expand,
          children: [
            MouseRegion(
              cursor: SystemMouseCursors.move,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => openTaskEditor(context, task: task),
                onVerticalDragStart: compact
                    ? null
                    : (_) => setState(() => _active = true),
                onVerticalDragUpdate: compact
                    ? null
                    : (d) => setState(() => _moveDy += d.delta.dy),
                onVerticalDragEnd: compact ? null : (_) => _commit(),
                onLongPressStart: compact
                    ? (_) => setState(() => _active = true)
                    : null,
                onLongPressMoveUpdate: compact
                    ? (d) => setState(() => _moveDy = d.offsetFromOrigin.dy)
                    : null,
                onLongPressEnd: compact ? (_) => _commit() : null,
                child: body,
              ),
            ),
            handle,
          ],
        ),
      ),
    );
  }
}
