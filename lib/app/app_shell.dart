import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../data/providers.dart' show syncServiceProvider, syncStatusProvider;
import '../data/sync.dart' show SyncState;
import '../effects/glitch_switcher.dart';
import '../effects/rank_slam.dart';
import '../features/stats/stats_providers.dart';
import '../effects/shake.dart';
import '../l10n/strings.dart';
import '../theme/chamfer.dart';
import '../theme/crt_settings.dart';
import '../theme/glow.dart';
import '../theme/motion.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/hud_controls.dart';
import '../widgets/hud_icons.dart';
import '../widgets/hud_panel.dart';
import '../widgets/interactive.dart';
import '../widgets/low_poly_background.dart';
import '../widgets/paint_utils.dart';
import '../widgets/rulers.dart';
import '../features/timer/timer_mini_bar.dart';
import '../features/timer/timer_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'destinations.dart';
import 'settings.dart';

/// Persistent chrome: rail (desktop) or bottom bar (phone), header bar,
/// low-poly background, rulers and the glitch transition (spec 19).
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  DateTime? _lastBack;

  void _go(int i) {
    widget.shell.goBranch(i, initialLocation: i == widget.shell.currentIndex);
  }

  bool _textFocused() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    return ctx != null &&
        ctx.findAncestorStateOfType<EditableTextState>() != null;
  }

  /// Android back (spec 19.5): pop the branch stack, else go to DASH, else
  /// "press back again to exit".
  Future<bool> _onBack() async {
    // 1) Sheets on the root navigator, 2) dialogs and pages pushed inside
    // the current tab, 3) router routes.
    final root = Navigator.of(context, rootNavigator: true);
    if (root.canPop()) {
      await root.maybePop();
      return true;
    }
    final branch = widget
        .shell
        .route
        .branches[widget.shell.currentIndex]
        .navigatorKey
        .currentState;
    if (branch != null && branch.canPop()) {
      await branch.maybePop();
      return true;
    }
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
      return true;
    }
    if (widget.shell.currentIndex != 0) {
      _go(0);
      return true;
    }
    final now = DateTime.now();
    if (_lastBack != null &&
        now.difference(_lastBack!) < const Duration(seconds: 2)) {
      return false; // let the system exit
    }
    _lastBack = now;
    if (mounted) showHudToast(context, S.pressBackAgain);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppSettingsScope.of(context);
    final c = HudColors.of(context);
    final wide = !HudTheme.of(context).compact;
    final fx = HudEffects.of(context);
    final index = widget.shell.currentIndex;
    final dest = destinations[index];

    final shortcuts = <ShortcutActivator, VoidCallback>{
      for (var i = 0; i < 7; i++)
        SingleActivator(
          LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + i),
        ): () {
          if (!_textFocused()) _go(i);
        },
      const SingleActivator(LogicalKeyboardKey.keyB, control: true): () =>
          settings.railCollapsed = !settings.railCollapsed,
      const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): () {
        final r = GoRouter.of(context);
        if (r.canPop()) r.pop();
      },
    };

    final content = Stack(
      fit: StackFit.expand,
      children: [
        if (!c.soft)
          LowPolyBackground(
            seed: dest.seed,
            animate: c.isDark && !fx.reducedMotion,
          ),
        EdgeRulers(
          child: Shaker(
            amplitude: fx.reducedMotion
                ? 0
                : switch (settings.shake) {
                    ShakeLevel.off => 0,
                    ShakeLevel.low => 2,
                    ShakeLevel.high => 5,
                  },
            child: RankWatcher(
              child: GlitchSwitcher(
                switchKey: index,
                reducedMotion: fx.reducedMotion,
                child: widget.shell,
              ),
            ),
          ),
        ),
      ],
    );

    // The tree shape stays the same across the breakpoint so the branch
    // navigators (GlobalKeys) are never rebuilt; only the chrome changes.
    return BackButtonListener(
      onBackButtonPressed: _onBack,
      child: CallbackShortcuts(
        bindings: shortcuts,
        child: Focus(
          autofocus: true,
          child: ColoredBox(
            color: c.canvas,
            child: SafeArea(
              bottom: false,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (wide)
                    _Rail(
                      index: index,
                      collapsed: settings.railCollapsed,
                      onSelect: _go,
                      onToggle: () =>
                          settings.railCollapsed = !settings.railCollapsed,
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _HeaderBar(caption: dest.caption, wide: wide),
                        Expanded(child: content),
                        if (!wide && index != 4)
                          TimerMiniBar(onOpen: () => _go(4)),
                        if (!wide) _BottomBar(index: index, onSelect: _go),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ Rail ---

class _Rail extends StatelessWidget {
  const _Rail({
    required this.index,
    required this.collapsed,
    required this.onSelect,
    required this.onToggle,
  });

  final int index;
  final bool collapsed;
  final ValueChanged<int> onSelect;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    return AnimatedContainer(
      duration: Motion.normal,
      curve: Motion.normalCurve,
      width: collapsed ? 64 : 200,
      decoration: BoxDecoration(
        color: c.chrome,
        border: Border(
          right: BorderSide(color: c.primary, width: Stroke.normal),
        ),
      ),
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: collapsed ? 64 : 200,
          maxWidth: collapsed ? 64 : 200,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 56,
                child: Row(
                  children: [
                    const SizedBox(width: 20),
                    HudIcon(
                      HudIconData.skull,
                      color: c.primaryHot,
                      size: 24,
                      glow: GlowLevel.g2,
                    ),
                    if (!collapsed) ...[
                      const SizedBox(width: Sp.s3),
                      Expanded(
                        child: HudText(
                          S.appName,
                          style: t.label,
                          color: c.title,
                          maxLines: 1,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const TickDivider(),
              const SizedBox(height: Sp.s2),
              // Items plus one selection bar that slides between them.
              Stack(
                children: [
                  Column(
                    children: [
                      for (var i = 0; i < destinations.length; i++)
                        _RailItem(
                          d: destinations[i],
                          selected: i == index,
                          collapsed: collapsed,
                          onTap: () => onSelect(i),
                        ),
                    ],
                  ),
                  AnimatedPositioned(
                    duration: Motion.fast,
                    curve: Motion.fastCurve,
                    left: 0,
                    top: index * 48.0,
                    width: 4,
                    height: 48,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: c.primaryHot,
                          boxShadow: [
                            BoxShadow(
                              color: c.primaryHot.withValues(alpha: 0.6),
                              blurRadius: 8,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const Spacer(),
              if (index != 4 && !collapsed)
                TimerMiniBar(onOpen: () => onSelect(4), vertical: true),
              Align(
                alignment: collapsed ? Alignment.center : Alignment.centerRight,
                child: HudIconButtonLite(
                  icon: collapsed ? HudIconData.expand : HudIconData.collapse,
                  label: collapsed ? S.expandRail : S.collapseRail,
                  onTap: onToggle,
                ),
              ),
              const TickDivider(),
              _RailSyncFooter(
                collapsed: collapsed,
                onTap: () => onSelect(6),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    required this.d,
    required this.selected,
    required this.collapsed,
    required this.onTap,
  });

  final Destination d;
  final bool selected;
  final bool collapsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    return Interactive(
      onTap: onTap,
      semanticLabel: '${d.number} ${d.label}',
      toggled: selected,
      corners: const Corners(),
      builder: (context, s) => AnimatedContainer(
        duration: Motion.micro,
        height: 48,
        color: selected
            ? c.primary.withValues(alpha: 0.12)
            : (s.hovered
                  ? c.primary.withValues(alpha: 0.08)
                  : c.bg.withValues(alpha: 0)),
        child: Row(
          children: [
            const SizedBox(width: 4),
            SizedBox(width: collapsed ? 16 : 12),
            if (!collapsed) ...[
              HudText(
                d.number,
                style: t.caption,
                color: selected ? c.primaryHot : c.dim,
              ),
              const SizedBox(width: Sp.s2),
            ],
            HudIcon(
              d.icon,
              color: selected ? c.primaryHot : c.primary.withValues(alpha: 0.7),
              size: 22,
              glow: selected ? GlowLevel.g2 : GlowLevel.g1,
            ),
            if (!collapsed) ...[
              const SizedBox(width: Sp.s3),
              Expanded(
                child: HudText(
                  d.label,
                  style: t.label,
                  color: selected ? c.title : c.primary,
                  glow: selected ? GlowLevel.g2 : GlowLevel.g1,
                  maxLines: 1,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Small frameless icon button used in the chrome.
class _RailSyncFooter extends ConsumerWidget {
  const _RailSyncFooter({required this.collapsed, required this.onTap});
  final bool collapsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final svc = ref.watch(syncServiceProvider);
    final st = ref.watch(syncStatusProvider).value ?? svc.status;
    final (label, col) = switch (st.state) {
      SyncState.localOnly => (S.localOnly, c.info),
      SyncState.idle => (S.syncSynced, c.live),
      SyncState.syncing => (S.syncSyncing, c.primaryHot),
      SyncState.error => (S.syncError, c.alarm),
    };
    return Interactive(
      onTap: onTap,
      semanticLabel: label,
      corners: const Corners(),
      builder: (_, s) => Container(
        color: s.hovered
            ? c.primary.withValues(alpha: 0.08)
            : const Color(0x00000000),
        padding: const EdgeInsets.all(Sp.s3),
        child: Row(
          mainAxisAlignment: collapsed
              ? MainAxisAlignment.center
              : MainAxisAlignment.start,
          children: [
            StatusLamp(color: col),
            if (!collapsed) ...[
              const SizedBox(width: Sp.s2),
              Expanded(
                child: HudText(
                  label,
                  style: t.caption,
                  color: col,
                  maxLines: 1,
                ),
              ),
              HudText(S.version, style: t.caption),
            ],
          ],
        ),
      ),
    );
  }
}

class HudIconButtonLite extends StatelessWidget {
  const HudIconButtonLite({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final HudIconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    return Interactive(
      onTap: onTap,
      semanticLabel: label,
      builder: (context, s) => SizedBox.square(
        dimension: 40,
        child: Center(
          child: HudIcon(
            icon,
            color: s.hovered ? c.primaryHot : c.primary.withValues(alpha: 0.7),
            size: 18,
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Header ---

class _HeaderBar extends StatelessWidget {
  const _HeaderBar({required this.caption, required this.wide});
  final String caption;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: c.chrome,
        border: Border(
          bottom: BorderSide(
            color: c.primary.withValues(alpha: 0.6),
            width: Stroke.hairline,
          ),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: Sp.s3),
      child: Row(
        children: [
          Flexible(flex: wide ? 0 : 1, child: TitleCaption(caption)),
          const SizedBox(width: Sp.s4),
          if (wide) ...[
            const Expanded(child: _LiveTicker()),
            const SizedBox(width: Sp.s4),
            const _Clock(),
          ] else ...[
            _RankBadge(style: t.caption),
            const SizedBox(width: Sp.s1),
            HudIconButtonLite(
              icon: HudIconData.config,
              label: S.navConfig,
              onTap: () => GoRouter.of(context).go('/settings'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Phone header: the live rank in its rank colour.
class _RankBadge extends ConsumerWidget {
  const _RankBadge({required this.style});
  final HudTextStyle style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final score = ref.watch(styleScoreProvider);
    final c = HudColors.of(context);
    final color = score == null ? c.dim : rankColor(c, score.rank);
    return CustomPaint(
      painter: ChamferFramePainter(
        fill: const Color(0x00000000),
        frame: color,
        frameWidth: Stroke.hairline,
        cut: 4,
        corners: Corners.topLeftOnly,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Sp.s2, vertical: 2),
        child: HudText(
          '${S.rank} ${score?.rank.label ?? '--'}',
          style: style,
          color: color,
        ),
      ),
    );
  }
}

/// Live clock and date in `live` green.
class _Clock extends StatefulWidget {
  const _Clock();
  @override
  State<_Clock> createState() => _ClockState();
}

class _ClockState extends State<_Clock> {
  late Timer _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => setState(() => _now = DateTime.now()),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  static const _months = [
    'JAN',
    'FEB',
    'MAR',
    'APR',
    'MAY',
    'JUN',
    'JUL',
    'AUG',
    'SEP',
    'OCT',
    'NOV',
    'DEC',
  ];

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    String two(int v) => v.toString().padLeft(2, '0');
    final txt =
        '${two(_now.day)} ${_months[_now.month - 1]}  '
        '${two(_now.hour)}:${two(_now.minute)}:${two(_now.second)}';
    return HudText(txt, style: HudType.of(context).label, color: c.live);
  }
}

/// Slow marquee (desktop only).
class _Ticker extends StatefulWidget {
  const _Ticker({super.key, required this.text});
  final String text;
  @override
  State<_Ticker> createState() => _TickerState();
}

class _TickerState extends State<_Ticker> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((d) {
    _offset.value = d.inMilliseconds / 1000 * 30; // 30 px/s
  });
  final _offset = ValueNotifier<double>(0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = HudEffects.of(context).reducedMotion;
    if (reduce && _ticker.isActive) _ticker.stop();
    if (!reduce && !_ticker.isActive) _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _offset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = HudType.of(context);
    final c = HudColors.of(context);
    final style = t.caption.style.copyWith(color: c.primary);
    final item = '${widget.text}    //    ';
    final tp = TextPainter(
      text: TextSpan(text: item, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final w = tp.width;
    tp.dispose();
    return ClipRect(
      child: ValueListenableBuilder<double>(
        valueListenable: _offset,
        builder: (context, off, _) => OverflowBox(
          alignment: Alignment.centerLeft,
          maxWidth: double.infinity,
          child: Transform.translate(
            offset: Offset(-(off % w), 0),
            child: Text(item * 4, style: style, maxLines: 1, softWrap: false),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ Bottom bar ---

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.index, required this.onSelect});
  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final inMore = moreDestinations.contains(index);
    final slots = [
      for (final i in phoneSlots) (destinations[i], i),
      // The MORE slot shows the active MORE destination while it is open.
      (inMore ? destinations[index] : null, -1),
    ];
    final selectedSlot = inMore ? 4 : phoneSlots.indexOf(index);
    return Container(
      decoration: BoxDecoration(
        color: c.chrome,
        border: Border(
          top: BorderSide(color: c.primary, width: Stroke.normal),
        ),
      ),
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      height: 64 + MediaQuery.paddingOf(context).bottom,
      child: LayoutBuilder(
        builder: (context, box) {
          final slotW = box.maxWidth / slots.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: Motion.fast,
                curve: Motion.fastCurve,
                left: slotW * selectedSlot + slotW * 0.2,
                top: 0,
                width: slotW * 0.6,
                height: 3,
                child: ColoredBox(color: c.primaryHot),
              ),
              Row(
                children: [
                  for (var s = 0; s < slots.length; s++)
                    Expanded(
                      child: _Slot(
                        icon: slots[s].$1?.icon ?? HudIconData.more,
                        label: slots[s].$1?.label ?? S.navMore,
                        selected: s == selectedSlot,
                        onTap: s < 4
                            ? () => onSelect(slots[s].$2)
                            : () => _openMore(context),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  void _openMore(BuildContext context) {
    showHudSheet(context, (ctx) {
      final c = HudColors.of(ctx);
      final t = HudType.of(ctx);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final i in moreDestinations)
            Interactive(
              onTap: () {
                Navigator.of(ctx).pop();
                onSelect(i);
              },
              semanticLabel: destinations[i].label,
              corners: const Corners(),
              builder: (_, s) => Container(
                height: 56,
                color: s.hovered || i == index
                    ? c.primary.withValues(alpha: 0.1)
                    : c.bg.withValues(alpha: 0),
                padding: const EdgeInsets.symmetric(horizontal: Sp.s4),
                child: Row(
                  children: [
                    HudText(
                      destinations[i].number,
                      style: t.caption,
                      color: c.primaryHot,
                    ),
                    const SizedBox(width: Sp.s3),
                    HudIcon(destinations[i].icon, color: c.primary, size: 22),
                    const SizedBox(width: Sp.s3),
                    HudText(destinations[i].label, style: t.label),
                  ],
                ),
              ),
            ),
        ],
      );
    });
  }
}

class _Slot extends StatelessWidget {
  const _Slot({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final HudIconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    return Interactive(
      onTap: onTap,
      semanticLabel: label,
      toggled: selected,
      corners: const Corners(),
      builder: (context, s) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          HudIcon(
            icon,
            color: selected ? c.primaryHot : c.primary.withValues(alpha: 0.7),
            size: 22,
            glow: selected ? GlowLevel.g2 : GlowLevel.none,
          ),
          const SizedBox(height: Sp.s1),
          HudText(
            label,
            style: t.caption,
            color: selected ? c.primaryHot : c.primary.withValues(alpha: 0.8),
            maxLines: 1,
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------- Sheet ---

/// Phone bottom sheet: slides up, top corners chamfered L, notch handle.
Future<void> showHudSheet(BuildContext context, WidgetBuilder builder) {
  return Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: true,
      barrierColor: const Color(0xCC000000),
      barrierLabel: S.navMore,
      transitionDuration: Motion.normal,
      reverseTransitionDuration: Motion.fast,
      pageBuilder: (ctx, anim, _) {
        final c = HudColors.of(ctx);
        return Align(
          alignment: Alignment.bottomCenter,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, 1),
              end: Offset.zero,
            ).animate(CurvedAnimation(parent: anim, curve: Motion.normalCurve)),
            child: CustomPaint(
              painter: ChamferFramePainter(
                fill: c.chrome,
                frame: c.primary,
                frameWidth: Stroke.heavy,
                cut: Chamfer.l,
                corners: Corners.top,
              ),
              child: Padding(
                padding: EdgeInsets.only(
                  top: Sp.s3,
                  bottom: Sp.s4 + MediaQuery.paddingOf(ctx).bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Column(
                        children: [
                          for (var i = 0; i < 3; i++)
                            Container(
                              margin: const EdgeInsets.only(bottom: 3),
                              width: 28 - i * 6.0,
                              height: 1.5,
                              color: c.primary.withValues(alpha: 0.6),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: Sp.s2),
                    builder(ctx),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// Ticker text with the live timer state (spec 2.3 / 19.2).
class _LiveTicker extends ConsumerWidget {
  const _LiveTicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(timerControllerProvider);
    final cfg = pomodoroOf(AppSettingsScope.of(context));
    final timer = s.isIdle
        ? 'TIMER IDLE'
        : S.tickerTimer(phaseLabel(s, cfg), s.running ? 'RUNNING' : 'PAUSED');
    final score = ref.watch(styleScoreProvider);
    final streak = ref.watch(overallStreaksProvider)?.current;
    final text = S.tickerIdle
        .replaceFirst('TIMER IDLE', timer)
        .replaceFirst('STREAK --', 'STREAK ${streak ?? '--'}')
        .replaceFirst('RANK --', 'RANK ${score?.rank.label ?? '--'}');
    return _Ticker(key: ValueKey(text), text: text);
  }
}
