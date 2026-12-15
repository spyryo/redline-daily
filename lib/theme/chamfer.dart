import 'package:flutter/widgets.dart';

/// Which corners are cut.
@immutable
class Corners {
  const Corners({
    this.topLeft = false,
    this.topRight = false,
    this.bottomRight = false,
    this.bottomLeft = false,
  });

  final bool topLeft, topRight, bottomRight, bottomLeft;

  /// Signature panel cut: top-left and bottom-right. Spec 15.2.
  static const signature = Corners(topLeft: true, bottomRight: true);
  static const all = Corners(
    topLeft: true,
    topRight: true,
    bottomRight: true,
    bottomLeft: true,
  );
  static const topLeftOnly = Corners(topLeft: true);
  static const top = Corners(topLeft: true, topRight: true);

  @override
  bool operator ==(Object other) =>
      other is Corners &&
      other.topLeft == topLeft &&
      other.topRight == topRight &&
      other.bottomRight == bottomRight &&
      other.bottomLeft == bottomLeft;

  @override
  int get hashCode => Object.hash(topLeft, topRight, bottomRight, bottomLeft);
}

/// App-wide shape mode. Glass and Slate switch chamfers to rounded rects;
/// set once per build by the app root.
abstract final class ShapeMode {
  static bool glass = false;
  static bool soft = false;
}

/// Builds a chamfered path inside [r] (a rounded rectangle in glass/soft mode).
Path chamferPath(Rect r, double cut, Corners corners) {
  if (ShapeMode.glass || ShapeMode.soft) {
    final rad = (cut * 0.9 + 3).clamp(0.0, r.shortestSide / 2);
    return Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(rad)));
  }
  final c = cut.clamp(0.0, r.shortestSide / 2);
  final p = Path();
  // Start top edge, going clockwise.
  p.moveTo(r.left + (corners.topLeft ? c : 0), r.top);
  if (corners.topRight) {
    p.lineTo(r.right - c, r.top);
    p.lineTo(r.right, r.top + c);
  } else {
    p.lineTo(r.right, r.top);
  }
  if (corners.bottomRight) {
    p.lineTo(r.right, r.bottom - c);
    p.lineTo(r.right - c, r.bottom);
  } else {
    p.lineTo(r.right, r.bottom);
  }
  if (corners.bottomLeft) {
    p.lineTo(r.left + c, r.bottom);
    p.lineTo(r.left, r.bottom - c);
  } else {
    p.lineTo(r.left, r.bottom);
  }
  if (corners.topLeft) {
    p.lineTo(r.left, r.top + c);
  } else {
    p.lineTo(r.left, r.top);
  }
  p.close();
  return p;
}

/// A [ShapeBorder] with clipped corners. Used for every card, button, dialog
/// and input. Spec 2.3 / 15.2.
class ChamferedBorder extends OutlinedBorder {
  const ChamferedBorder({
    this.cut = 10,
    this.corners = Corners.signature,
    super.side,
  });

  final double cut;
  final Corners corners;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.strokeInset);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      chamferPath(rect.deflate(side.strokeInset), cut, corners);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      chamferPath(rect, cut, corners);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none || side.width == 0) return;
    final inset = side.width / 2;
    canvas.drawPath(
      chamferPath(rect.deflate(inset), cut, corners),
      side.toPaint()..strokeJoin = StrokeJoin.miter,
    );
  }

  @override
  ChamferedBorder copyWith({BorderSide? side, double? cut, Corners? corners}) =>
      ChamferedBorder(
        side: side ?? this.side,
        cut: cut ?? this.cut,
        corners: corners ?? this.corners,
      );

  @override
  ShapeBorder scale(double t) =>
      ChamferedBorder(side: side.scale(t), cut: cut * t, corners: corners);

  @override
  bool operator ==(Object other) =>
      other is ChamferedBorder &&
      other.cut == cut &&
      other.corners == corners &&
      other.side == side;

  @override
  int get hashCode => Object.hash(cut, corners, side);
}
