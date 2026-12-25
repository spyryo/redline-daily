import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../audio/sound_service.dart';
import '../data/models.dart';
import '../data/providers.dart';
import '../domain/rank.dart';
import '../features/habits/habit_providers.dart' show todayProvider;
import '../features/stats/stats_providers.dart';
import '../l10n/strings.dart';
import '../theme/crt_settings.dart';
import '../theme/glow.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'celebration_queue.dart';
import 'shake.dart';

/// Rank colours (spec 7): D dim, C teal, B amber, A orange, S yellow,
/// SSS green with extra glow.
Color rankColor(HudColors c, Rank r) => switch (r) {
  Rank.d => c.dim,
  Rank.c => c.info,
  Rank.b => c.primary,
  Rank.a => c.primaryHot,
  Rank.s => c.title,
  Rank.sss => c.live,
};

/// Device-local memory of the last rank shown, so a slam plays once per
/// change and not on every launch.
const kLastRankKey = 'local.rank.last';

/// Watches the style score: stores one snapshot per day and plays the rank
/// slam when the rank changes. Wraps the app content.
class RankWatcher extends ConsumerStatefulWidget {
  const RankWatcher({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<RankWatcher> createState() => _RankWatcherState();
}

class _RankWatcherState extends ConsumerState<RankWatcher> {
  Rank? _last;
  bool _loaded = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    ref.read(settingsRepositoryProvider).get(kLastRankKey).then((v) {
      _last = Rank.values.where((r) => r.name == v).firstOrNull;
      _loaded = true;
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onScore(StyleScore score) {
    _debounce?.cancel();
    // Wait for a burst of edits (e.g. several ticks) to settle.
    _debounce = Timer(const Duration(milliseconds: 600), () {
      if (!mounted || !_loaded) return;
      final today = ref.read(todayProvider).value;
      if (today != null) {
        ref
            .read(rankRepositoryProvider)
            .putSnapshot(
              RankSnapshot(
                date: today,
                score: score.score,
                rank: score.rank.label,
              ),
            );
      }
      final r = score.rank;
      final prev = _last;
      _last = r;
      if (prev == r) return;
      ref.read(settingsRepositoryProvider).set(kLastRankKey, r.name);
      if (prev == null) return; // first ever value: no slam
      showRankSlam(context, r, up: r.index > prev.index);
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<StyleScore?>(styleScoreProvider, (_, next) {
      if (next != null) _onScore(next);
    });
    return widget.child;
  }
}

/// Rank slam (spec 15.7): the letter starts at 3x and transparent, snaps to
/// 0.9x at 60%, settles at 1x; at impact a 30 ms white-amber flash, a
/// 5 px / 240 ms shake, a glitch and the stinger. Rank down: 1.6x -> 1x,
/// red, no flash.
void showRankSlam(BuildContext context, Rank rank, {required bool up}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  final colors = HudColors.of(context);
  final compact = HudTheme.of(context).compact;
  final fx = HudEffects.of(context);
  final sound = SoundScope.of(context);
  final shake = Shaker.handle(context);
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => HudTheme(
      colors: colors,
      compact: compact,
      child: HudEffects(
        crt: fx.crt,
        reducedMotion: fx.reducedMotion,
        child: _Slam(
          rank: rank,
          up: up,
          onImpact: fx.reducedMotion ? () {} : shake,
          onDone: () {
            if (entry.mounted) entry.remove();
          },
        ),
      ),
    ),
  );
  CelebrationQueue.run(Duration(milliseconds: up ? 2000 : 1400), () {
    if (!overlay.mounted) return;
    sound.play(up ? Sfx.rankUp : Sfx.rankDown);
    overlay.insert(entry);
  });
}

class _Slam extends StatefulWidget {
  const _Slam({
    required this.rank,
    required this.up,
    required this.onImpact,
    required this.onDone,
  });
  final Rank rank;
  final bool up;
  final VoidCallback onImpact, onDone;

  @override
  State<_Slam> createState() => _SlamState();
}

class _SlamState extends State<_Slam> with SingleTickerProviderStateMixin {
  late final AnimationController _a;
  bool _impacted = false;
  late final bool _reduced;

  // Timeline (fraction of total): slam in, hold, fade out.
  static const _slamEnd = 0.30;

  @override
  void initState() {
    super.initState();
    _a = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.up ? 2000 : 1400),
    )..addListener(_tick);
    _a.forward().whenComplete(widget.onDone);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = HudEffects.of(context).reducedMotion;
  }

  void _tick() {
    if (!_impacted && _a.value >= _slamEnd * 0.6) {
      _impacted = true;
      widget.onImpact();
    }
    setState(() {});
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  double get _scale {
    final p = (_a.value / _slamEnd).clamp(0.0, 1.0);
    if (_reduced) return 1;
    final from = widget.up ? 3.0 : 1.6;
    if (p < 0.6) return from + (0.9 - from) * Curves.easeIn.transform(p / 0.6);
    return 0.9 + 0.1 * Curves.easeOut.transform((p - 0.6) / 0.4);
  }

  double get _opacity {
    final v = _a.value;
    if (v < _slamEnd * 0.6) {
      return _reduced
          ? v / (_slamEnd * 0.6)
          : (v / (_slamEnd * 0.6)).clamp(0.0, 1.0);
    }
    if (v > 0.8) return ((1 - v) / 0.2).clamp(0.0, 1.0);
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final col = widget.up ? rankColor(c, widget.rank) : c.alarm;
    final impactT = _a.value - _slamEnd * 0.6;
    final flash = widget.up && !_reduced && impactT >= 0 && impactT < 0.015;
    final glitch = !_reduced && impactT >= 0 && impactT < 0.06;
    final letterSize =
        (HudTheme.of(context).compact ? 120.0 : 200.0) * (widget.up ? 1 : 0.7);
    final letter = Text(
      widget.rank.label,
      style: t.display.style.copyWith(
        fontSize: letterSize,
        color: col,
        height: 1,
      ),
    );
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(
            color: const Color(0xFF000000).withValues(alpha: 0.55 * _opacity),
          ),
          if (flash) const ColoredBox(color: Color(0x26FFE6B0)),
          Center(
            child: Opacity(
              opacity: _opacity,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Transform.scale(
                    scale: _scale,
                    child: Stack(
                      children: [
                        if (glitch) ...[
                          Transform.translate(
                            offset: const Offset(-6, 0),
                            child: Opacity(
                              opacity: 0.6,
                              child: DefaultTextStyle.merge(
                                style: TextStyle(color: c.info),
                                child: Text(
                                  widget.rank.label,
                                  style: letter.style!.copyWith(color: c.info),
                                ),
                              ),
                            ),
                          ),
                          Transform.translate(
                            offset: const Offset(6, 0),
                            child: Opacity(
                              opacity: 0.6,
                              child: Text(
                                widget.rank.label,
                                style: letter.style!.copyWith(color: c.alarm),
                              ),
                            ),
                          ),
                        ],
                        Glow(
                          level: widget.rank == Rank.sss
                              ? GlowLevel.g3
                              : GlowLevel.g2,
                          child: letter,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Sp.s4),
                  HudText(
                    widget.up
                        ? S.rankUp(widget.rank.label)
                        : S.rankDown(widget.rank.label),
                    style: t.h1,
                    color: col,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
