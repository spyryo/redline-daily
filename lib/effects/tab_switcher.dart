import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../theme/crt_settings.dart';
import '../theme/motion.dart';

/// Tab change: the new screen fades in while sliding a few pixels from the
/// side it sits on in the menu. The child is never duplicated (the branch
/// navigators hold GlobalKeys), and only opacity and position animate, so
/// nothing is laid out or repainted during the move.
class TabSwitcher extends StatefulWidget {
  const TabSwitcher({
    super.key,
    required this.index,
    required this.reducedMotion,
    required this.child,
  });

  final int index;
  final bool reducedMotion;
  final Widget child;

  @override
  State<TabSwitcher> createState() => _TabSwitcherState();
}

class _TabSwitcherState extends State<TabSwitcher>
    with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(
    vsync: this,
    duration: Motion.normal,
    value: 1,
  );
  late final Animation<double> _fade = CurvedAnimation(
    parent: _a,
    curve: const Interval(0, 0.7, curve: Curves.easeOut),
  );
  late final Animation<double> _move = CurvedAnimation(
    parent: _a,
    curve: Curves.easeOutCubic,
  );
  double _side = 1;

  @override
  void didUpdateWidget(TabSwitcher old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    _side = widget.index > old.index ? 1 : -1;
    _a.duration = widget.reducedMotion ? Motion.micro : Motion.normal;
    _a.forward(from: 0);
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _fade,
    child: AnimatedBuilder(
      animation: _move,
      child: RepaintBoundary(child: widget.child),
      builder: (context, child) => Transform.translate(
        offset: Offset(
          widget.reducedMotion ? 0 : 28 * _side * (1 - _move.value),
          0,
        ),
        child: child,
      ),
    ),
  );
}

/// Detail screens rise a little and fade in.
class RiseTransition extends StatelessWidget {
  const RiseTransition({
    super.key,
    required this.animation,
    required this.child,
  });
  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final a = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final fade = FadeTransition(opacity: a, child: child);
    if (HudEffects.of(context).reducedMotion) return fade;
    return SlideTransition(
      position: Tween(
        begin: const Offset(0, 0.04),
        end: Offset.zero,
      ).animate(a),
      child: fade,
    );
  }
}

/// go_router page using [RiseTransition].
class RisePage<T> extends CustomTransitionPage<T> {
  RisePage({super.key, required super.child})
    : super(
        transitionDuration: Motion.normal,
        reverseTransitionDuration: Motion.fast,
        transitionsBuilder: (context, animation, _, child) =>
            RiseTransition(animation: animation, child: child),
      );
}
