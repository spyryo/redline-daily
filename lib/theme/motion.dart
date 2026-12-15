import 'package:flutter/animation.dart';

/// Motion tokens tuned for instant, snappy transitions.
abstract final class Motion {
  static const micro = Duration(milliseconds: 65);
  static const fast = Duration(milliseconds: 110);
  static const normal = Duration(milliseconds: 150);
  static const slow = Duration(milliseconds: 220);
  static const slam = Duration(milliseconds: 280);
  static const glitchShort = Duration(milliseconds: 90);
  static const glitchTransition = Duration(milliseconds: 120);

  static const Curve microCurve = Curves.easeOut;
  static const Curve fastCurve = Curves.easeOutCubic;
  static const Curve normalCurve = Curves.easeOutQuart;
  static const Curve slowCurve = Curves.easeInOutCubic;
}
