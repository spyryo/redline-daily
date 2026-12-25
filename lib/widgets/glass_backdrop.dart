import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';

/// Glass theme backdrop: the drawn sea and sky, cover-fitted, with a light blue
/// wash so panels and white text stay readable over bright clouds.
///
/// The picture is decoded at the screen's pixel width only (cacheWidth), and
/// sits in its own RepaintBoundary so scrolling never repaints it.
class GlassBackdrop extends StatelessWidget {
  const GlassBackdrop({super.key, required this.child});
  final Widget child;

  static const asset = 'assets/backgrounds/sea.webp';

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final mq = MediaQuery.of(context);
    final px = (mq.size.width * mq.devicePixelRatio).round().clamp(320, 2160);
    return ColoredBox(
      color: c.bg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  asset,
                  fit: BoxFit.cover,
                  alignment: Alignment.bottomCenter,
                  cacheWidth: px,
                  filterQuality: FilterQuality.medium,
                  gaplessPlayback: true,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x40124A8C),
                        Color(0x1A1C6FC4),
                        Color(0x4D0B4E8F),
                      ],
                      stops: [0, 0.55, 1],
                    ),
                  ),
                ),
              ],
            ),
          ),
          BackdropGroup(child: child),
        ],
      ),
    );
  }
}
