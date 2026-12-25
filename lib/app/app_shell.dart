import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../data/providers.dart' show syncServiceProvider, syncStatusProvider;
import '../data/sync.dart' show SyncState;
import '../effects/tab_switcher.dart';
import '../effects/focus_success.dart';
import '../effects/rank_slam.dart';
import '../features/desktop_widget/desktop_widget.dart';
import '../features/report/report_view.dart' show RecapWatcher;
import '../platform/widget_sync.dart';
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
import '../widgets/brand_mark.dart';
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
/// low-poly background, rulers and the tab transition.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  DateTime? _lastBack;

  /// The phone bar shrinks while reading down and grows back on the way up.
  final _barSmall = ValueNotifier(false);

  bool _onScroll(UserScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    if (n.direction == ScrollDirection.reverse) _barSmall.value = true;
    if (n.direction == ScrollDirection.forward) _barSmall.value = false;
    return false;
  }

  @override
  void dispose() {
    _barSmall.dispose();
    super.dispose();
  }

  void _go(int i) {
    _barSmall.value = false;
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
        // Still, not drifting: a moving mesh redraws every screen all the
        // time, even when nothing else happens.
        if (!c.soft)
          LowPolyBackground(seed: dest.seed, animate: false),
        _Edges(
          rulers: !c.glass && !c.soft,
          child: Shaker(
            amplitude: fx.reducedMotion
                ? 0
                : switch (settings.shake) {
                    ShakeLevel.off => 0,
                    ShakeLevel.low => 2,
                    ShakeLevel.high => 5,
                  },
            child: RankWatcher(
              child: FocusWatcher(
                child: WidgetSyncHost(
                  child: RecapWatcher(
                    child: TabSwitcher(
                      index: index,
                      reducedMotion: fx.reducedMotion,
                      child: widget.shell,
                    ),
                  ),
                ),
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
                        Expanded(
                          child: NotificationListener<UserScrollNotification>(
                            onNotification: _onScroll,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                content,
                                if (!wide)
                                  Align(
                                    alignment: Alignment.bottomCenter,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (index != 4)
                                          Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: Sp.s5,
                                              vertical: Sp.s2,
                                            ),
                                            child: TimerMiniBar(
                                              onOpen: () => _go(4),
                                            ),
                                          ),
                                        ValueListenableBuilder(
                                          valueListenable: _barSmall,
                                          builder: (_, small, _) => _PillBar(
                                            index: index,
                                            small: small,
                                            onSelect: _go,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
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
                    const BrandMark(size: 24),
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
                        decoration: BoxDecoration(color: c.primaryHot),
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
              _RailSyncFooter(collapsed: collapsed, onTap: () => onSelect(6)),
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
          if (wide)
            TitleCaption(caption)
          else
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: TitleCaption(caption),
              ),
            ),
          const SizedBox(width: Sp.s4),
          if (wide) ...[
            const Expanded(child: _StatusLine()),
            const SizedBox(width: Sp.s4),
            const _Clock(),
            const _WidgetButton(),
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

/// Desktop: shrink the window to the widget.
class _WidgetButton extends ConsumerWidget {
  const _WidgetButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(widgetWindowProvider) == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(left: Sp.s2),
          child: HudIconButtonLite(
            icon: HudIconData.widget,
            label: S.widgetMode,
            onTap: () => openDesktopWidget(context, ref),
          ),
        );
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

// ------------------------------------------------------------ Bottom bar ---

/// Phone navigation: a pill floating over the content. It shrinks to icons
/// while scrolling down; the highlight slides between tabs and the chosen
/// icon hops.
class _PillBar extends StatelessWidget {
  const _PillBar({
    required this.index,
    required this.small,
    required this.onSelect,
  });
  final int index;
  final bool small;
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
    final screen = MediaQuery.sizeOf(context).width;
    final width = small ? 268.0 : (screen - Sp.s4 * 2).clamp(268.0, 460.0);
    final height = small ? 48.0 : 64.0;
    final slotW = (width - 8) / slots.length;
    return Padding(
      padding: EdgeInsets.only(
        bottom: Sp.s3 + MediaQuery.paddingOf(context).bottom,
      ),
      child: AnimatedContainer(
        duration: Motion.normal,
        curve: Curves.easeOutCubic,
        width: width,
        height: height,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: c.glass ? const Color(0xF20D4580) : c.chrome,
          borderRadius: BorderRadius.circular(32),
          border: Border.all(
            color: c.primary.withValues(alpha: 0.55),
            width: Stroke.hairline,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x59000000),
              blurRadius: 18,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Stack(
          children: [
            AnimatedPositioned(
              duration: Motion.normal,
              curve: Curves.easeOutCubic,
              left: slotW * selectedSlot,
              top: 0,
              bottom: 0,
              width: slotW,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c.primaryHot.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(28),
                ),
              ),
            ),
            Row(
              children: [
                for (var s = 0; s < slots.length; s++)
                  Expanded(
                    child: _Slot(
                      icon: slots[s].$1?.icon ?? HudIconData.more,
                      label: slots[s].$1?.label ?? S.navMore,
                      selected: s == selectedSlot,
                      small: small,
                      onTap: s < 4
                          ? () => onSelect(slots[s].$2)
                          : () => _openMore(context),
                    ),
                  ),
              ],
            ),
          ],
        ),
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
    required this.small,
    required this.onTap,
  });

  final HudIconData icon;
  final String label;
  final bool selected, small;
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
      builder: (context, s) => ClipRect(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _Hop(
              active: selected,
              child: HudIcon(
                icon,
                color: selected ? c.primaryHot : c.primary,
                size: 22,
              ),
            ),
            // The label folds away with the bar.
            AnimatedSize(
              duration: Motion.normal,
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: small
                  ? const SizedBox(width: 0, height: 0)
                  : Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: HudText(
                          label,
                          style: t.caption,
                          color: selected ? c.primaryHot : c.primary,
                          maxLines: 1,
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

/// Icon hop when its tab becomes the active one.
class _Hop extends StatefulWidget {
  const _Hop({required this.active, required this.child});
  final bool active;
  final Widget child;
  @override
  State<_Hop> createState() => _HopState();
}

class _HopState extends State<_Hop> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: Motion.slam);

  @override
  void didUpdateWidget(_Hop old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active && !HudEffects.of(context).reducedMotion) {
      _a.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _a,
    child: widget.child,
    builder: (_, child) {
      final hop = _a.isAnimating ? math.sin(_a.value * math.pi) : 0.0;
      return Transform.translate(
        offset: Offset(0, -5 * hop),
        child: Transform.scale(scale: 1 + 0.14 * hop, child: child),
      );
    },
  );
}

/// Ruler ticks around the screen, in the themes that have them.
class _Edges extends StatelessWidget {
  const _Edges({required this.rulers, required this.child});
  final bool rulers;
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      rulers ? EdgeRulers(child: child) : child;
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

/// One quiet line in the desktop header: streak, rank and timer.
class _StatusLine extends ConsumerWidget {
  const _StatusLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(timerControllerProvider);
    final cfg = pomodoroOf(AppSettingsScope.of(context));
    final timer = s.isIdle
        ? 'TIMER IDLE'
        : S.tickerTimer(phaseLabel(s, cfg), s.running ? 'RUNNING' : 'PAUSED');
    final score = ref.watch(styleScoreProvider);
    final streak = ref.watch(overallStreaksProvider)?.current;
    return HudText(
      'STREAK ${streak ?? 0}  //  RANK ${score?.rank.label ?? '--'}  //  $timer',
      style: HudType.of(context).caption,
      maxLines: 1,
    );
  }
}
