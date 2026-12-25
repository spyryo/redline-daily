import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../audio/sound_service.dart';
import '../domain/progression.dart';
import '../domain/report.dart' show hoursText;
import '../features/timer/timer_controller.dart';
import '../l10n/strings.dart';
import '../theme/crt_settings.dart';
import '../theme/glow.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/hud_controls.dart';
import 'celebration_queue.dart';
import 'shake.dart';

/// Listens to the timer from the app shell, so a finished session is
/// celebrated whichever tab is open.
class FocusWatcher extends ConsumerStatefulWidget {
  const FocusWatcher({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<FocusWatcher> createState() => _FocusWatcherState();
}

class _FocusWatcherState extends ConsumerState<FocusWatcher> {
  late final StreamSubscription<TimerEvent> _sub;

  @override
  void initState() {
    super.initState();
    _sub = ref.read(timerControllerProvider.notifier).events.listen(_onEvent);
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }

  void _onEvent(TimerEvent e) {
    if (!mounted) return;
    if (e.kind == TimerEventKind.breakDone) {
      showHudToast(context, S.breakOver);
      return;
    }
    showFocusSuccess(
      context,
      title: e.kind == TimerEventKind.focusDone
          ? S.focusComplete
          : S.sessionSaved,
      label: e.label,
      ms: e.ms,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

const kFocusSuccessLength = Duration(milliseconds: 2600);

/// Focus complete: the ring closes, a tick is drawn inside it, sparks fly
/// and the time counts up. The same weight as a rank up.
void showFocusSuccess(
  BuildContext context, {
  required String title,
  required String label,
  required int ms,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  final colors = HudColors.of(context);
  final theme = HudTheme.of(context);
  final fx = HudEffects.of(context);
  final sound = SoundScope.of(context);
  final shake = fx.reducedMotion ? () {} : Shaker.handle(context);
  CelebrationQueue.run(kFocusSuccessLength, () {
    if (!overlay.mounted) return;
    sound.play(Sfx.rankUp);
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => HudTheme(
        colors: colors,
        compact: theme.compact,
        cleanFont: theme.cleanFont,
        child: HudEffects(
          crt: fx.crt,
          reducedMotion: fx.reducedMotion,
          child: _Success(
            title: title,
            label: label,
            ms: ms,
            onImpact: shake,
            onDone: () {
              if (entry.mounted) entry.remove();
            },
          ),
        ),
      ),
    );
    overlay.insert(entry);
  });
}

class _Success extends StatefulWidget {
  const _Success({
    required this.title,
    required this.label,
    required this.ms,
    required this.onImpact,
    required this.onDone,
  });
  final String title, label;
  final int ms;
  final VoidCallback onImpact, onDone;

  @override
  State<_Success> createState() => _SuccessState();
}

class _SuccessState extends State<_Success>
    with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(
    vsync: this,
    duration: kFocusSuccessLength,
  );
  bool _hit = false;

  static const _ringEnd = 0.24, _tickEnd = 0.36, _out = 0.86;

  double _part(double from, double to, [Curve c = Curves.easeOutCubic]) =>
      c.transform(((_a.value - from) / (to - from)).clamp(0.0, 1.0));

  @override
  void initState() {
    super.initState();
    _a.addListener(() {
      if (!_hit && _a.value >= _ringEnd) {
        _hit = true;
        widget.onImpact();
      }
    });
    _a.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final reduced = HudEffects.of(context).reducedMotion;
    final size = HudTheme.of(context).compact ? 168.0 : 220.0;
    final xp = widget.ms ~/ 60000 * kXpPerFocusMinute;
    Widget line(double from, Widget child) {
      final v = _part(from, from + 0.14);
      return Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, reduced ? 0 : 14 * (1 - v)),
          child: child,
        ),
      );
    }

    return IgnorePointer(
      child: Semantics(
        liveRegion: true,
        label: '${widget.title}. ${widget.label}',
        child: ExcludeSemantics(
          child: AnimatedBuilder(
            animation: _a,
            builder: (context, _) => Opacity(
              opacity:
                  _part(0, 0.06) * (1 - _part(_out, 1, Curves.easeInCubic)),
              child: ColoredBox(
                color: const Color(0xCC04121F),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(Sp.s5),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Transform.scale(
                          scale: reduced
                              ? 1
                              : 0.8 +
                                    0.2 *
                                        _part(0, _tickEnd, Curves.easeOutBack),
                          child: CustomPaint(
                            size: Size.square(size),
                            painter: _SuccessPainter(
                              ring: reduced
                                  ? 1
                                  : _part(0, _ringEnd, Curves.easeInOutCubic),
                              tick: reduced ? 1 : _part(_ringEnd, _tickEnd),
                              burst: reduced ? 1 : _part(_ringEnd, 0.62),
                              color: c.live,
                              track: c.primary.withValues(alpha: 0.18),
                            ),
                          ),
                        ),
                        const SizedBox(height: Sp.s5),
                        line(
                          _ringEnd,
                          HudText(
                            widget.title,
                            style: t.h1,
                            color: c.live,
                            textAlign: TextAlign.center,
                          ),
                        ),
                        const SizedBox(height: Sp.s2),
                        line(
                          _ringEnd + 0.04,
                          HudText(
                            '${hoursText((widget.ms * (reduced ? 1 : _part(_ringEnd, 0.55))).round())}  //  ${widget.label}',
                            style: t.label,
                            maxLines: 1,
                          ),
                        ),
                        if (xp > 0) ...[
                          const SizedBox(height: Sp.s3),
                          line(
                            _ringEnd + 0.1,
                            HudText(S.plusXp(xp), style: t.h2, color: c.title),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SuccessPainter extends CustomPainter {
  _SuccessPainter({
    required this.ring,
    required this.tick,
    required this.burst,
    required this.color,
    required this.track,
  });
  final double ring, tick, burst;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 14;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(c, r, stroke..color = track);
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2,
      math.pi * 2 * ring,
      false,
      stroke..color = color,
    );
    if (tick > 0) {
      final p = Path()
        ..moveTo(c.dx - r * 0.42, c.dy + r * 0.02)
        ..lineTo(c.dx - r * 0.1, c.dy + r * 0.34)
        ..lineTo(c.dx + r * 0.46, c.dy - r * 0.32);
      final m = p.computeMetrics().first;
      canvas.drawPath(
        m.extractPath(0, m.length * tick),
        stroke
          ..strokeWidth = 11
          ..strokeJoin = StrokeJoin.round,
      );
    }
    if (burst > 0 && burst < 1) {
      final fade = 1 - burst;
      canvas.drawCircle(
        c,
        r + 60 * burst,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5 * fade
          ..color = color.withValues(alpha: 0.6 * fade),
      );
      final spark = Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 4
        ..color = color.withValues(alpha: fade);
      for (var i = 0; i < 18; i++) {
        final a = i * math.pi * 2 / 18;
        final d = Offset(math.cos(a), math.sin(a));
        final from = r + 12 + (i.isEven ? 78 : 48) * burst;
        canvas.drawLine(c + d * from, c + d * (from + 16 * fade), spark);
      }
    }
  }

  @override
  bool shouldRepaint(_SuccessPainter o) =>
      o.ring != ring || o.tick != tick || o.burst != burst;
}
