import '../l10n/strings.dart';
import '../widgets/hud_icons.dart';

/// The seven top-level channels (spec 19.1).
class Destination {
  const Destination(
    this.number,
    this.label,
    this.path,
    this.icon,
    this.caption,
    this.seed, {
    this.stage,
  });

  final String number;
  final String label;
  final String path;
  final HudIconData icon;
  final String caption;

  /// Low-poly background seed: each screen gets its own pattern.
  final int seed;

  /// Stage in which the module is built (placeholder until then).
  final String? stage;
}

const destinations = <Destination>[
  Destination(
    '01',
    S.navDash,
    '/',
    HudIconData.dash,
    S.captionDash,
    101,
    stage: 'STAGE 7',
  ),
  Destination(
    '02',
    S.navHabits,
    '/habits',
    HudIconData.habits,
    S.captionHabits,
    202,
    stage: 'STAGE 4',
  ),
  Destination(
    '03',
    S.navPlan,
    '/plan',
    HudIconData.plan,
    S.captionPlan,
    303,
    stage: 'STAGE 5',
  ),
  Destination(
    '04',
    S.navAttend,
    '/attendance',
    HudIconData.attend,
    S.captionAttend,
    404,
    stage: 'STAGE 4',
  ),
  Destination(
    '05',
    S.navTimer,
    '/timer',
    HudIconData.timer,
    S.captionTimer,
    505,
    stage: 'STAGE 6',
  ),
  Destination(
    '06',
    S.navStats,
    '/stats',
    HudIconData.stats,
    S.captionStats,
    606,
    stage: 'STAGE 7',
  ),
  Destination(
    '07',
    S.navConfig,
    '/settings',
    HudIconData.config,
    S.captionConfig,
    707,
  ),
];

/// Phone bottom bar: DASH | HABITS | PLAN | TIMER | MORE (spec 19.3).
const phoneSlots = [0, 1, 2, 4];

/// Destinations reached through the MORE sheet.
const moreDestinations = [3, 5, 6];
