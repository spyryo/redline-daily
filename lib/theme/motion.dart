import 'package:flutter/animation.dart';

/// Motion tokens long enough to read as smooth, short enough to stay quick.
abstract final class Motion {
  static const micro = Duration(milliseconds: 100);
  static const fast = Duration(milliseconds: 180);
  static const normal = Duration(milliseconds: 260);
  static const slow = Duration(milliseconds: 360);
  static const slam = Duration(milliseconds: 420);
  static const glitchShort = Duration(milliseconds: 160);

  static const Curve microCurve = Curves.easeOut;
  static const Curve fastCurve = Curves.easeOutCubic;
  static const Curve normalCurve = Curves.easeOutQuart;
  static const Curve slowCurve = Curves.easeInOutCubic;
}
