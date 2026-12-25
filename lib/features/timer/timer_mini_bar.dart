import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/settings.dart';
import '../../data/providers.dart';
import '../../domain/timer_engine.dart';
import '../../l10n/strings.dart';
import '../../theme/glow.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/hud_icons.dart';
import '../../widgets/interactive.dart';
import '../../effects/motion_widgets.dart';
import 'timer_controller.dart';

/// While a timer is running or paused mid-round and the user is elsewhere:
/// a 36 px green bar `FOCUS 24:13 [PAUSE]` (spec 19.6). Tap opens TIMER.
class TimerMiniBar extends ConsumerStatefulWidget {
  const TimerMiniBar({super.key, required this.onOpen, this.vertical = false});
  final VoidCallback onOpen;

  /// Rail version (narrower, two lines).
  final bool vertical;

  @override
  ConsumerState<TimerMiniBar> createState() => _TimerMiniBarState();
}

class _TimerMiniBarState extends ConsumerState<TimerMiniBar> {
  Timer? _tick;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(timerControllerProvider);
    if (s.isIdle) {
      _tick?.cancel();
      _tick = null;
      return const SizedBox.shrink();
    }
    _tick ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final cfg = pomodoroOf(AppSettingsScope.of(context));
    final now = ref.watch(clockProvider).nowUtcMs();
    final time = s.mode == TimerMode.pomodoro
        ? clockText(s.remainingMs(now, cfg))
        : stopwatchText(s.elapsedMs(now));
    final col = s.running ? c.live : c.title;
    final ctl = ref.read(timerControllerProvider.notifier);

    return Interactive(
      onTap: widget.onOpen,
      semanticLabel: '${phaseLabel(s, cfg)} $time',
      builder: (context, st) => Container(
        height: widget.vertical ? 52 : 36,
        decoration: BoxDecoration(
          color: col.withValues(alpha: st.hovered ? 0.22 : 0.12),
          border: Border(
            top: BorderSide(color: col, width: Stroke.normal),
            bottom: BorderSide(color: col, width: Stroke.normal),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: Sp.s3),
        child: Row(
          children: [
            Pulse(
              enabled: s.running,
              child: HudIcon(
                HudIconData.timer,
                color: col,
                size: 16,
                glow: GlowLevel.g1,
              ),
            ),
            const SizedBox(width: Sp.s2),
            Expanded(
              child: widget.vertical
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        HudText(
                          phaseLabel(s, cfg),
                          style: t.caption,
                          color: col,
                          maxLines: 1,
                        ),
                        HudText(
                          time,
                          style: t.label,
                          color: col,
                          glow: GlowLevel.g2,
                        ),
                      ],
                    )
                  : HudText(
                      '${phaseLabel(s, cfg)}  $time',
                      style: t.label,
                      color: col,
                      glow: GlowLevel.g2,
                      maxLines: 1,
                    ),
            ),
            Interactive(
              onTap: ctl.toggle,
              semanticLabel: s.running ? S.pause : S.resume,
              builder: (context, b) => SizedBox.square(
                dimension: 32,
                child: Center(
                  child: HudIcon(
                    s.running ? HudIconData.pause : HudIconData.play,
                    color: b.hovered ? c.primaryHot : col,
                    size: 14,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
