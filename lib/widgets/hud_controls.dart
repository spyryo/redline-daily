import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../audio/sound_service.dart';
import '../theme/chamfer.dart';
import '../theme/crt_settings.dart';
import '../theme/glow.dart';
import '../theme/motion.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'interactive.dart';
import 'paint_utils.dart';

const _clear = Color(0x00000000);

// ---------------------------------------------------------------- Toggle ---

/// Chamfered track (44 x 22) with a square thumb. Spec 15.6.
class HudToggle extends StatelessWidget {
  const HudToggle({
    super.key,
    required this.value,
    required this.onChanged,
    required this.semanticLabel,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final compact = HudTheme.of(context).compact;
    return Interactive(
      onTap: onChanged == null
          ? null
          : () {
              SoundScope.of(context).play(value ? Sfx.toggleOff : Sfx.toggleOn);
              onChanged!(!value);
            },
      semanticLabel: semanticLabel,
      toggled: value,
      builder: (context, s) {
        final frame = !s.enabled
            ? c.dim.withValues(alpha: 0.5)
            : value
            ? c.primary
            : (s.hovered ? c.primary : c.dim);
        return Padding(
          padding: EdgeInsets.symmetric(vertical: compact ? 13 : 7),
          child: SizedBox(
            width: 44,
            height: 22,
            child: CustomPaint(
              painter: ChamferFramePainter(
                fill: value ? c.primary.withValues(alpha: 0.2) : _clear,
                frame: frame,
                frameWidth: Stroke.normal,
                cut: Chamfer.s,
                corners: Corners.signature,
              ),
              child: AnimatedAlign(
                duration: Motion.fast,
                curve: Motion.fastCurve,
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: StatusLampSquare(
                    color: value ? c.primary : c.dim,
                    glow: value ? GlowLevel.g2 : GlowLevel.none,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A plain 14 px square, optionally glowing (toggle thumb, slider thumb).
class StatusLampSquare extends StatelessWidget {
  const StatusLampSquare({
    super.key,
    required this.color,
    this.glow = GlowLevel.none,
    this.size = 14,
  });
  final Color color;
  final GlowLevel glow;
  final double size;

  @override
  Widget build(BuildContext context) {
    final g = effectiveGlow(context, glow);
    return CustomPaint(
      size: Size.square(size),
      painter: _SquarePainter(color, g),
    );
  }
}

class _SquarePainter extends CustomPainter {
  _SquarePainter(this.color, this.glow);
  final Color color;
  final GlowLevel glow;
  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    if (glow != GlowLevel.none) {
      final (sigma, alpha) = kGlowSpec[glow]!;
      canvas.drawRect(
        r,
        Paint()
          ..color = color.withValues(alpha: alpha)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma),
      );
    }
    canvas.drawRect(r, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SquarePainter o) => o.color != color || o.glow != glow;
}

// -------------------------------------------------------------- Checkbox ---

/// 28 px chamfered check box with an animated polyline tick. Spec 15.6.
class HudCheckbox extends StatefulWidget {
  const HudCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    required this.semanticLabel,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String semanticLabel;

  @override
  State<HudCheckbox> createState() => _HudCheckboxState();
}

class _HudCheckboxState extends State<HudCheckbox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(
    vsync: this,
    duration: Motion.glitchShort,
    value: widget.value ? 1 : 0,
  );

  @override
  void didUpdateWidget(HudCheckbox old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) {
      widget.value ? _a.forward() : _a.reverse();
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final compact = HudTheme.of(context).compact;
    final target = compact ? 48.0 : 36.0;
    return Interactive(
      onTap: widget.onChanged == null
          ? null
          : () => widget.onChanged!(!widget.value),
      semanticLabel: widget.semanticLabel,
      toggled: widget.value,
      builder: (context, s) => SizedBox.square(
        dimension: target,
        child: Center(
          child: AnimatedBuilder(
            animation: _a,
            builder: (context, _) => CustomPaint(
              size: const Size.square(28),
              painter: _CheckPainter(
                frame: !s.enabled
                    ? c.dim
                    : (widget.value || s.hovered ? c.primaryHot : c.primary),
                tick: c.live,
                t: _a.value,
                glow: effectiveGlow(context, GlowLevel.g3),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter({
    required this.frame,
    required this.tick,
    required this.t,
    required this.glow,
  });
  final Color frame, tick;
  final double t;
  final GlowLevel glow;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(Stroke.normal / 2);
    canvas.drawPath(
      chamferPath(r, Chamfer.s, Corners.signature),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = Stroke.normal
        ..color = frame,
    );
    if (t <= 0) return;
    final p = Path()
      ..moveTo(size.width * 0.22, size.height * 0.52)
      ..lineTo(size.width * 0.42, size.height * 0.72)
      ..lineTo(size.width * 0.80, size.height * 0.28);
    final m = p.computeMetrics().first;
    strokeGlow(
      canvas,
      m.extractPath(0, m.length * t),
      tick,
      Stroke.heavy + 0.5,
      t >= 1 ? glow : GlowLevel.none,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter o) =>
      o.t != t || o.frame != frame || o.tick != tick || o.glow != glow;
}

// ---------------------------------------------------------- SegmentedBar ---

/// Always-segmented progress bar: 10 px segments, 12 px tall, 3 px gap.
/// The leading segment flickers. Spec 15.6.
class SegmentedBar extends StatefulWidget {
  const SegmentedBar({
    super.key,
    required this.value,
    this.alarm = false,
    this.marker,
    this.segments,
  });

  /// 0..1
  final double value;
  final bool alarm;

  /// Optional target marker (0..1).
  final double? marker;

  /// Fixed segment count. Null fills the available width.
  final int? segments;

  @override
  State<SegmentedBar> createState() => _SegmentedBarState();
}

class _SegmentedBarState extends State<SegmentedBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flicker = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  void _syncFlicker() {
    final fx = HudEffects.of(context);
    final reduce =
        fx.reducedMotion ||
        MediaQuery.maybeDisableAnimationsOf(context) == true;
    final run =
        !reduce &&
        fx.crt != CrtIntensity.off &&
        widget.value > 0 &&
        widget.value < 1;
    if (!run) {
      if (_flicker.isAnimating) {
        _flicker.stop();
        _flicker.value = 0;
      }
    } else if (!_flicker.isAnimating) {
      _flicker.repeat();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncFlicker();
  }

  @override
  void didUpdateWidget(SegmentedBar old) {
    super.didUpdateWidget(old);
    _syncFlicker();
  }

  @override
  void dispose() {
    _flicker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final col = widget.alarm ? c.alarm : c.primary;
    final glow = effectiveGlow(context, GlowLevel.g1);
    return Semantics(
      value: '${(widget.value * 100).round()}%',
      child: SizedBox(
        height: widget.marker != null ? 18 : 12,
        // Fills from empty on first show and eases to each new value, so
        // the segments light up one after another.
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: widget.value.clamp(0.0, 1.0)),
          duration: MediaQuery.maybeDisableAnimationsOf(context) == true
              ? Duration.zero
              : const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
          builder: (context, value, _) => AnimatedBuilder(
            animation: _flicker,
            builder: (context, _) => CustomPaint(
              size: Size.infinite,
              painter: _BarPainter(
                value: value,
                on: col,
                off: c.dim.withValues(alpha: 0.35),
                markerColor: c.title,
                marker: widget.marker,
                segments: widget.segments,
                flicker: _flicker.value,
                glow: glow,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter({
    required this.value,
    required this.on,
    required this.off,
    required this.markerColor,
    required this.marker,
    required this.segments,
    required this.flicker,
    required this.glow,
  });

  final double value;
  final Color on, off, markerColor;
  final double? marker;
  final int? segments;
  final double flicker;
  final GlowLevel glow;

  @override
  void paint(Canvas canvas, Size size) {
    const segW = 10.0, gap = 3.0, segH = 12.0;
    final n = segments ?? ((size.width + gap) / (segW + gap)).floor();
    if (n <= 0) return;
    final w = segments == null ? segW : (size.width - gap * (n - 1)) / n;
    final filled = (value * n).round();
    final onPaint = Paint()..color = on;
    final glowPaint = glow == GlowLevel.none
        ? null
        : (Paint()
            ..color = on.withValues(alpha: kGlowSpec[glow]!.$2)
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              kGlowSpec[glow]!.$1,
            ));
    final offPaint = Paint()
      ..color = off
      ..style = PaintingStyle.stroke
      ..strokeWidth = Stroke.hairline;
    for (var i = 0; i < n; i++) {
      final r = Rect.fromLTWH(i * (w + gap), 0, w, segH);
      if (i < filled) {
        final lead = i == filled - 1;
        final p = lead && flicker > 0.85
            ? (Paint()..color = on.withValues(alpha: 0.45))
            : onPaint;
        if (glowPaint != null) canvas.drawRect(r, glowPaint);
        canvas.drawRect(r, p);
      } else {
        canvas.drawRect(r.deflate(0.5), offPaint);
      }
    }
    if (marker != null) {
      final x = (marker! * n).round() * (w + gap) - gap / 2;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, 18),
        Paint()
          ..color = markerColor
          ..strokeWidth = Stroke.normal,
      );
    }
  }

  @override
  bool shouldRepaint(_BarPainter o) =>
      o.value != value ||
      o.flicker != flicker ||
      o.on != on ||
      o.marker != marker ||
      o.glow != glow;
}

// ---------------------------------------------------------- CountStepper ---

/// `[ - ]  03 / 05  [ + ]` with a segmented bar beneath and tick-up.
class CountStepper extends StatelessWidget {
  const CountStepper({
    super.key,
    required this.value,
    required this.target,
    required this.onChanged,
    required this.label,
  });

  final int value;
  final int target;
  final ValueChanged<int> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = HudType.of(context);
    final c = HudColors.of(context);
    String pad(num v) => v.round().toString().padLeft(2, '0');
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _StepBtn(
              minus: true,
              label: '$label -1',
              onTap: value > 0
                  ? () {
                      SoundScope.of(context).play(Sfx.countInc, rate: 0.85);
                      onChanged(value - 1);
                    }
                  : null,
            ),
            const SizedBox(width: Sp.s4),
            TickUp(
              value: value.toDouble(),
              builder: (v) => HudText(
                '${pad(v)} / ${pad(target)}',
                style: t.numberBig,
                color: value >= target ? c.live : c.primary,
              ),
            ),
            const SizedBox(width: Sp.s4),
            _StepBtn(
              minus: false,
              label: '$label +1',
              onTap: () {
                // Pitch rises with the count (spec 18.1).
                SoundScope.of(
                  context,
                ).play(Sfx.countInc, rate: 1 + 0.06 * (value + 1).clamp(0, 12));
                onChanged(value + 1);
              },
            ),
          ],
        ),
        const SizedBox(height: Sp.s2),
        SegmentedBar(
          value: target == 0 ? 0 : value / target,
          segments: target.clamp(1, 30),
        ),
      ],
    );
  }
}

class _StepBtn extends StatelessWidget {
  const _StepBtn({
    required this.minus,
    required this.label,
    required this.onTap,
  });
  final bool minus;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final size = HudTheme.of(context).compact ? 48.0 : 40.0;
    return Interactive(
      onTap: onTap,
      semanticLabel: label,
      builder: (context, s) {
        final col = !s.enabled
            ? c.dim
            : (s.hovered || s.pressed ? c.primaryHot : c.primary);
        return SizedBox.square(
          dimension: size,
          child: CustomPaint(
            painter: ChamferFramePainter(
              fill: s.pressed ? col.withValues(alpha: 0.25) : _clear,
              frame: col,
              frameWidth: Stroke.normal,
              cut: Chamfer.s,
              corners: Corners.signature,
            ),
            child: CustomPaint(painter: _PlusMinus(col, minus)),
          ),
        );
      },
    );
  }
}

class _PlusMinus extends CustomPainter {
  _PlusMinus(this.color, this.minus);
  final Color color;
  final bool minus;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = Stroke.heavy
      ..strokeCap = StrokeCap.square;
    final c = size.center(Offset.zero);
    canvas.drawLine(c - const Offset(7, 0), c + const Offset(7, 0), p);
    if (!minus) {
      canvas.drawLine(c - const Offset(0, 7), c + const Offset(0, 7), p);
    }
  }

  @override
  bool shouldRepaint(_PlusMinus o) => o.color != color || o.minus != minus;
}

/// Animates a number from its previous value over 500 ms, easeOutExpo.
class TickUp extends StatelessWidget {
  const TickUp({super.key, required this.value, required this.builder});
  final double value;
  final Widget Function(double v) builder;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) == true;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value),
      duration: reduce ? Duration.zero : const Duration(milliseconds: 420),
      curve: Curves.easeOutExpo,
      builder: (_, v, _) => builder(v),
    );
  }
}

// ---------------------------------------------------------------- Slider ---

/// 2 px track, 14 px square thumb, ticks every 10%, boxed readout on drag.
class HudSlider extends StatefulWidget {
  const HudSlider({
    super.key,
    required this.value,
    required this.onChanged,
    required this.semanticLabel,
  });

  /// 0..1
  final double value;
  final ValueChanged<double>? onChanged;
  final String semanticLabel;

  @override
  State<HudSlider> createState() => _HudSliderState();
}

class _HudSliderState extends State<HudSlider> {
  bool _drag = false;
  bool _focus = false;

  void _set(double dx, double w) =>
      widget.onChanged?.call((dx / w).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final enabled = widget.onChanged != null;
    return Semantics(
      slider: true,
      label: widget.semanticLabel,
      value: '${(widget.value * 100).round()}%',
      child: FocusableActionDetector(
        enabled: enabled,
        onShowFocusHighlight: (v) => setState(() => _focus = v),
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.arrowLeft): _Nudge(-0.05),
          SingleActivator(LogicalKeyboardKey.arrowRight): _Nudge(0.05),
        },
        actions: {
          _Nudge: CallbackAction<_Nudge>(
            onInvoke: (i) => widget.onChanged?.call(
              (widget.value + i.delta).clamp(0.0, 1.0),
            ),
          ),
        },
        mouseCursor: enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        child: LayoutBuilder(
          builder: (context, box) {
            final w = box.maxWidth;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: enabled ? (d) => _set(d.localPosition.dx, w) : null,
              onHorizontalDragStart: enabled
                  ? (d) {
                      setState(() => _drag = true);
                      _set(d.localPosition.dx, w);
                    }
                  : null,
              onHorizontalDragUpdate: enabled
                  ? (d) => _set(d.localPosition.dx, w)
                  : null,
              onHorizontalDragEnd: enabled
                  ? (_) => setState(() => _drag = false)
                  : null,
              child: SizedBox(
                height: 56,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _SliderPainter(
                          value: widget.value,
                          on: enabled ? c.primary : c.dim,
                          off: c.dim,
                          ring: _focus ? c.title : null,
                        ),
                      ),
                    ),
                    if (_drag)
                      Positioned(
                        left: (widget.value * w - 22).clamp(0.0, w - 44),
                        top: 0,
                        child: CustomPaint(
                          painter: ChamferFramePainter(
                            fill: c.surface,
                            frame: c.primary,
                            frameWidth: Stroke.hairline,
                            cut: 4,
                            corners: Corners.topLeftOnly,
                          ),
                          child: SizedBox(
                            width: 44,
                            child: HudText(
                              (widget.value * 100).round().toString().padLeft(
                                3,
                              ),
                              style: t.caption,
                              color: c.primary,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Nudge extends Intent {
  const _Nudge(this.delta);
  final double delta;
}

class _SliderPainter extends CustomPainter {
  _SliderPainter({
    required this.value,
    required this.on,
    required this.off,
    this.ring,
  });
  final double value;
  final Color on, off;
  final Color? ring;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height - 16;
    final x = value * size.width;
    final tick = Paint()
      ..color = off
      ..strokeWidth = Stroke.hairline;
    for (var i = 0; i <= 10; i++) {
      final tx = size.width * i / 10;
      canvas.drawLine(Offset(tx, y + 6), Offset(tx, y + 11), tick);
    }
    canvas.drawRect(
      Rect.fromLTWH(0, y - 1, size.width, 2),
      Paint()..color = off,
    );
    canvas.drawRect(Rect.fromLTWH(0, y - 1, x, 2), Paint()..color = on);
    final thumb = Rect.fromCenter(center: Offset(x, y), width: 14, height: 14);
    canvas.drawRect(thumb, Paint()..color = on);
    if (ring != null) {
      canvas.drawRect(
        thumb.inflate(4),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = Stroke.heavy
          ..color = ring!,
      );
    }
  }

  @override
  bool shouldRepaint(_SliderPainter o) =>
      o.value != value || o.on != on || o.ring != ring;
}

// ------------------------------------------------------------- TextField ---

/// Chamfered text field with a blinking block cursor. Spec 15.6.
class HudTextField extends StatefulWidget {
  const HudTextField({
    super.key,
    required this.label,
    this.controller,
    this.hint,
    this.error,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.maxLength,
    this.enabled = true,
    this.lines = 1,
    this.number = false,
  });

  /// Above the box; empty leaves it out.
  final String label;

  /// More than one: that many lines tall, growing with the text.
  final int lines;

  /// Centred, with the number keyboard.
  final bool number;
  final ValueChanged<String>? onSubmitted;
  final int? maxLength;

  /// Optional external focus node (e.g. a shortcut that focuses the field).
  final FocusNode? focusNode;
  final TextEditingController? controller;
  final String? hint;
  final String? error;
  final ValueChanged<String>? onChanged;
  final bool enabled;

  @override
  State<HudTextField> createState() => _HudTextFieldState();
}

class _HudTextFieldState extends State<HudTextField> {
  late final TextEditingController _ctl =
      widget.controller ?? TextEditingController();
  late final FocusNode _focus = widget.focusNode ?? FocusNode();
  void _onFocus() => setState(() {});
  bool _hover = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
    _ctl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    if (widget.controller == null) _ctl.dispose();
    _focus.removeListener(_onFocus);
    if (widget.focusNode == null) _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final compact = HudTheme.of(context).compact;
    final focused = _focus.hasFocus;
    final err = widget.error != null;
    final frame = !widget.enabled
        ? c.dim.withValues(alpha: 0.5)
        : err
        ? c.alarm
        : focused
        ? c.primary
        : (_hover ? c.primary.withValues(alpha: 0.7) : c.dim);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.label.isNotEmpty) ...[
          HudText(widget.label, style: t.label),
          const SizedBox(height: Sp.s1),
        ],
        MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          cursor: SystemMouseCursors.text,
          child: CustomPaint(
            painter: ChamferFramePainter(
              fill: c.field,
              frame: frame,
              frameWidth: focused ? Stroke.normal : Stroke.normal,
              cut: Chamfer.s,
              corners: Corners.signature,
              glow: focused
                  ? effectiveGlow(context, GlowLevel.g1)
                  : GlowLevel.none,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: Sp.s3,
                vertical: compact ? 14 : 10,
              ),
              child: Stack(
                children: [
                  if (_ctl.text.isEmpty && widget.hint != null)
                    IgnorePointer(
                      child: Text(
                        widget.hint!,
                        style: t.body.style.copyWith(color: c.dim),
                      ),
                    ),
                  EditableText(
                    controller: _ctl,
                    focusNode: _focus,
                    readOnly: !widget.enabled,
                    maxLines: widget.lines > 1 ? null : 1,
                    minLines: widget.lines > 1 ? widget.lines : null,
                    keyboardType: widget.lines > 1
                        ? TextInputType.multiline
                        : widget.number
                        ? const TextInputType.numberWithOptions(decimal: true)
                        : null,
                    textAlign: widget.number
                        ? TextAlign.center
                        : TextAlign.start,
                    inputFormatters: [
                      if (widget.maxLength != null)
                        LengthLimitingTextInputFormatter(widget.maxLength),
                    ],
                    style: t.body.style,
                    cursorColor: c.primary,
                    cursorWidth: 9,
                    cursorHeight: (t.body.style.fontSize ?? 16) * 1.1,
                    cursorOpacityAnimates: false,
                    backgroundCursorColor: c.dim,
                    selectionColor: c.primary.withValues(alpha: 0.3),
                    onChanged: widget.onChanged,
                    onSubmitted: widget.onSubmitted,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (err) ...[
          const SizedBox(height: Sp.s1),
          HudText('[!] ${widget.error}', style: t.caption, color: c.alarm),
        ],
      ],
    );
  }
}

// ------------------------------------------------------------ Segmented ---

/// Row of chamfered segments; selected is filled `primary`. Spec 15.6.
class HudSegmented<T> extends StatelessWidget {
  const HudSegmented({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final compact = HudTheme.of(context).compact;
    final entries = options.entries.toList();
    final control = CustomPaint(
      foregroundPainter: ChamferFramePainter(
        fill: _clear,
        frame: c.primary,
        frameWidth: Stroke.normal,
        cut: Chamfer.s,
        corners: Corners.signature,
      ),
      child: ClipPath(
        clipper: _ChamferClip(),
        child: IntrinsicHeight(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < entries.length; i++) ...[
                if (i > 0) Container(width: Stroke.hairline, color: c.primary),
                Interactive(
                  onTap: () {
                    SoundScope.of(context).play(Sfx.uiClick);
                    onChanged(entries[i].key);
                  },
                  semanticLabel: entries[i].value,
                  toggled: entries[i].key == selected,
                  corners: const Corners(),
                  builder: (context, s) {
                    final sel = entries[i].key == selected;
                    return AnimatedContainer(
                      duration: Motion.fast,
                      curve: Motion.fastCurve,
                      constraints: BoxConstraints(minHeight: compact ? 48 : 36),
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? Sp.s3 : Sp.s4,
                      ),
                      color: sel
                          ? c.primary
                          : (s.hovered
                                ? c.primary.withValues(alpha: 0.1)
                                : _clear),
                      alignment: Alignment.center,
                      child: HudText(
                        entries[i].value,
                        style: t.label,
                        color: sel ? c.onFill : c.primary,
                        glow: GlowLevel.none,
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
    // Too wide for the space (phones, large text): scroll sideways instead
    // of overflowing.
    return LayoutBuilder(
      builder: (context, box) => box.maxWidth.isFinite
          ? SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: control,
            )
          : control,
    );
  }
}

class _ChamferClip extends CustomClipper<Path> {
  @override
  Path getClip(Size size) =>
      chamferPath(Offset.zero & size, Chamfer.s, Corners.signature);
  @override
  bool shouldReclip(_ChamferClip old) => false;
}

// ----------------------------------------------------------------- Chips ---

/// 28 px chip, top-left chamfer only. Spec 15.6.
class HudChip extends StatelessWidget {
  const HudChip({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    return Interactive(
      onTap: onTap,
      semanticLabel: label,
      toggled: selected,
      corners: Corners.topLeftOnly,
      builder: (context, s) => CustomPaint(
        painter: ChamferFramePainter(
          fill: selected
              ? c.primary
              : (s.hovered ? c.primary.withValues(alpha: 0.1) : _clear),
          frame: c.primary,
          frameWidth: Stroke.hairline,
          cut: Chamfer.s,
          corners: Corners.topLeftOnly,
        ),
        child: SizedBox(
          height: HudTheme.of(context).compact ? 40 : 30,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Sp.s3),
            child: Center(
              widthFactor: 1,
              child: HudText(
                label,
                style: t.caption,
                color: selected ? c.onFill : c.primary,
                maxLines: 1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------- Loading ---

/// Segmented bar sweeping left to right + `LOADING...` with a blinking
/// cursor. Never a circular spinner.
class HudLoading extends StatefulWidget {
  const HudLoading({super.key, required this.text});
  final String text;

  @override
  State<HudLoading> createState() => _HudLoadingState();
}

class _HudLoadingState extends State<HudLoading>
    with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = HudType.of(context);
    return AnimatedBuilder(
      animation: _a,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SegmentedBar(value: _a.value),
          const SizedBox(height: Sp.s2),
          HudText(
            '${widget.text}${(_a.value * 2.4) % 1 > 0.5 ? '_' : ' '}',
            style: t.label,
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------- Toast ---

/// Shows a HUD toast for 3 s at the bottom.
void showHudToast(
  BuildContext context,
  String message, {
  bool error = false,
  String? actionLabel,
  VoidCallback? onAction,
}) {
  // Callers that outlive their row pass the overlay's own context, and the
  // root overlay has no overlay above it to look up.
  final overlay = switch (context) {
    StatefulElement(state: final OverlayState o) => o,
    _ => Overlay.of(context),
  };
  late OverlayEntry entry;
  Timer? timer;
  void close() {
    timer?.cancel();
    if (entry.mounted) entry.remove();
  }

  // Capture the theme now: the caller (e.g. a list row) may be rebuilt or
  // removed before the toast draws.
  final c = HudColors.of(context);
  final t = HudType.of(context);
  final compact = HudTheme.of(context).compact;
  final bottom = compact ? bottomInset(context) : Sp.s7;
  entry = OverlayEntry(
    builder: (ctx) {
      return Positioned(
        left: 0,
        right: 0,
        bottom: bottom,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Sp.s4),
            child: HudTheme(
              colors: c,
              compact: compact,
              child: CustomPaint(
                painter: ChamferFramePainter(
                  fill: c.surface,
                  frame: error ? c.alarm : c.primary,
                  frameWidth: Stroke.normal,
                  cut: Chamfer.s,
                  corners: Corners.signature,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Sp.s4,
                    vertical: Sp.s3,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StatusLamp(color: error ? c.alarm : c.live),
                      const SizedBox(width: Sp.s3),
                      Flexible(child: HudText(message, style: t.label)),
                      if (actionLabel != null) ...[
                        const SizedBox(width: Sp.s4),
                        GestureDetector(
                          onTap: () {
                            onAction?.call();
                            close();
                          },
                          child: HudText(
                            actionLabel,
                            style: t.label,
                            color: c.primaryHot,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
  overlay.insert(entry);
  timer = Timer(const Duration(seconds: 3), close);
}
