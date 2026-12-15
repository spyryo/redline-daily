import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../audio/sound_service.dart';
import '../l10n/strings.dart';
import '../theme/crt_settings.dart';
import '../theme/glow.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/hud_controls.dart';
import '../render3d/model_view.dart';

/// Cold-start splash (spec 16.1): terminal lines type out at 30 ms per
/// character, a skull rotates in the centre, then the screen glitches away.
/// Any key or tap skips it. With reduced motion the lines are skipped and
/// the skull simply fades.
class BootScreen extends StatefulWidget {
  const BootScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  static const lines = [
    'REDLINE DAILY OS v1.0',
    'LOADING FONT ........ OK',
    'MOUNTING DATABASE ... OK',
    'CALIBRATING CRT ..... OK',
    'SYNC: LOCAL ONLY',
  ];

  @override
  State<BootScreen> createState() => _BootScreenState();
}

class _BootScreenState extends State<BootScreen> with TickerProviderStateMixin {
  late final AnimationController _out = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 140),
  );
  final _focus = FocusNode();
  Timer? _timer;
  int _ms = 0;
  bool _leaving = false;
  bool _reduced = false;
  final _rng = math.Random();

  static const _lineGap = 75; // ms between line starts
  static const _charMs = 10;

  int get _typeEnd {
    final last = BootScreen.lines.length - 1;
    return last * _lineGap + BootScreen.lines[last].length * _charMs;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_timer != null) return;
    _reduced = HudEffects.of(context).reducedMotion;
    final end = _reduced ? 350 : _typeEnd + 140;
    _timer = Timer.periodic(const Duration(milliseconds: 30), (t) {
      if (!mounted) return;
      setState(() => _ms += 30);
      if (_ms >= end) _leave();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focus.requestFocus();
        SoundScope.of(context).play(Sfx.boot);
      }
    });
  }

  void _leave() {
    if (_leaving) return;
    _leaving = true;
    _timer?.cancel();
    if (!_reduced) SoundScope.of(context).play(Sfx.glitch);
    _out.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _out.dispose();
    _focus.dispose();
    super.dispose();
  }

  String _visible(int i) {
    final start = i * _lineGap;
    final n = ((_ms - start) / _charMs).floor();
    final line = BootScreen.lines[i];
    if (n <= 0) return '';
    return n >= line.length ? line : line.substring(0, n);
  }

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final cursorOn = (_ms ~/ 250).isEven;

    Widget content = Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Color(0xFF000000)),
        if (!_reduced)
          Positioned(
            left: Sp.s5,
            top: Sp.s5,
            right: Sp.s5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < BootScreen.lines.length; i++)
                  if (_ms >= i * _lineGap)
                    HudText(
                      _visible(i) +
                          (_visible(i).length < BootScreen.lines[i].length &&
                                  cursorOn
                              ? '_'
                              : ''),
                      style: t.label,
                      color: i == 0 ? c.title : c.primary,
                      glow: i == 0 ? GlowLevel.g2 : GlowLevel.g1,
                    ),
              ],
            ),
          ),
        Center(
          child: AnimatedOpacity(
            opacity: _reduced ? (_ms > 60 ? 1 : 0) : 1,
            duration: const Duration(milliseconds: 400),
            child: ModelView(
              'skull',
              color: c.primaryHot,
              size: 180,
              glow: GlowLevel.g3,
              interactive: false,
              semanticLabel: S.appName,
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: Sp.s6,
          child: Center(
            child: SizedBox(
              width: 260,
              child: Column(
                children: [
                  SegmentedBar(
                    value: (_ms / (_reduced ? 350 : _typeEnd + 140)).clamp(
                      0,
                      1,
                    ),
                    segments: 20,
                  ),
                  const SizedBox(height: Sp.s2),
                  HudText(S.appName, style: t.caption),
                ],
              ),
            ),
          ),
        ),
      ],
    );

    // Glitch exit: stepped horizontal jitter, RGB-ish ghost and fade.
    content = AnimatedBuilder(
      animation: _out,
      child: content,
      builder: (context, child) {
        if (_out.value == 0) return child!;
        if (_reduced) return Opacity(opacity: 1 - _out.value, child: child);
        final step = (_out.value * 7).floor();
        final dx = (step.isEven ? 1 : -1) * (4 + _rng.nextDouble() * 10);
        return Opacity(
          opacity: (1 - _out.value).clamp(0, 1),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Transform.translate(offset: Offset(dx, 0), child: child),
              Opacity(
                opacity: 0.35,
                child: Transform.translate(
                  offset: Offset(-dx * 1.6, 0),
                  child: ColorFiltered(
                    colorFilter: ColorFilter.mode(
                      c.info.withValues(alpha: 0.6),
                      BlendMode.srcATop,
                    ),
                    child: child,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );

    return Focus(
      focusNode: _focus,
      onKeyEvent: (_, e) {
        if (e is KeyDownEvent) _leave();
        return KeyEventResult.handled;
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _leave,
        child: Semantics(label: S.appName, button: true, child: content),
      ),
    );
  }
}
