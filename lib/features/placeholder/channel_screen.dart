import 'package:flutter/widgets.dart';

import '../../app/destinations.dart';
import '../../l10n/strings.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../theme/glow.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_icons.dart';
import '../../widgets/hud_panel.dart';

/// Placeholder for a module that is built in a later stage. Scrollable so
/// per-tab scroll position preservation can be checked.
class ChannelScreen extends StatelessWidget {
  const ChannelScreen({super.key, required this.index});
  final int index;

  @override
  Widget build(BuildContext context) {
    final d = destinations[index];
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final compact = HudTheme.of(context).compact;
    final gap = compact ? Sp.s3 : Sp.s4;
    return ListView(
      key: PageStorageKey('channel-$index'),
      padding: EdgeInsets.all(compact ? Sp.s3 : Sp.s5),
      children: [
        HudPanel.hero(
          title: '${d.number} // ${d.label}',
          lamp: LampState.idle,
          child: Row(
            children: [
              HudIcon(
                d.icon,
                color: c.primaryHot,
                size: 48,
                glow: GlowLevel.g2,
              ),
              const SizedBox(width: Sp.s5),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    HudText(S.channelOffline, style: t.h1),
                    const SizedBox(height: Sp.s2),
                    HudText(S.channelArrives(d.stage ?? ''), style: t.label),
                  ],
                ),
              ),
            ],
          ),
        ),
        for (var i = 0; i < 6; i++) ...[
          SizedBox(height: gap),
          HudPanel(
            title: '${d.label} // SLOT ${(i + 1).toString().padLeft(2, '0')}',
            staggerIndex: i + 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                HudText(
                  '${S.channelOffline} // ${d.caption}',
                  style: t.caption,
                ),
                const SizedBox(height: Sp.s2),
                SegmentedBar(value: (i + 1) / 7),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
