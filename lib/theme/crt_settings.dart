import 'package:flutter/widgets.dart';

/// CRT intensity. Spec 4. The overlay itself arrives in Stage 2; glow already
/// obeys this setting.
enum CrtIntensity { off, low, medium, full }

/// Effect settings visible to every widget.
class HudEffects extends InheritedWidget {
  const HudEffects({
    super.key,
    required this.crt,
    required this.reducedMotion,
    required super.child,
  });

  final CrtIntensity crt;
  final bool reducedMotion;

  static HudEffects of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HudEffects>() ??
      const HudEffects(
        crt: CrtIntensity.full,
        reducedMotion: false,
        child: SizedBox.shrink(),
      );

  @override
  bool updateShouldNotify(HudEffects old) =>
      old.crt != crt || old.reducedMotion != reducedMotion;
}
