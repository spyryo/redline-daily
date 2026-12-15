import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Screen shake on completion (spec 15.7): random offsets up to `amp` px
/// for 180 ms, decaying linearly. Applied to the main content only, never
/// the CRT overlay. `amp` 0 (or reduced motion) disables it.
class Shaker extends StatefulWidget {
  const Shaker({super.key, required this.amplitude, required this.child});

  /// Pixels; 0 = off.
  final double amplitude;
  final Widget child;

  /// Shakes the nearest [Shaker]; optional [amp] overrides the setting
  /// (rank slam uses 5 px for 240 ms).
  static void shake(
    BuildContext context, {
    double? amp,
    Duration duration = const Duration(milliseconds: 180),
  }) => context.findAncestorStateOfType<_ShakerState>()?.shake(amp, duration);

  /// Resolves the shaker now, for use after an await.
  static void Function() handle(BuildContext context) {
    final st = context.findAncestorStateOfType<_ShakerState>();
    return () {
      if (st != null && st.mounted) {
        st.shake(null, const Duration(milliseconds: 180));
      }
    };
  }

  @override
  State<Shaker> createState() => _ShakerState();
}

class _ShakerState extends State<Shaker> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this);
  final _rng = math.Random();
  double _amp = 0;

  void shake(double? amp, Duration d) {
    final a = amp ?? widget.amplitude;
    if (a <= 0) return;
    _amp = a;
    _a.duration = d;
    _a.forward(from: 0);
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
    builder: (context, child) {
      if (!_a.isAnimating) return child!;
      final k = _amp * (1 - _a.value);
      return Transform.translate(
        offset: Offset(
          (_rng.nextDouble() * 2 - 1) * k,
          (_rng.nextDouble() * 2 - 1) * k,
        ),
        child: child,
      );
    },
  );
}
