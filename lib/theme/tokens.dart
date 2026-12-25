import 'package:flutter/widgets.dart';

/// All colours in the app. Widgets read them through [HudColors.of].
/// Never hard-code a colour in a widget.
@immutable
class HudColors {
  const HudColors({
    required this.isDark,
    required this.bg,
    required this.surface,
    required this.text,
    required this.primary,
    required this.primaryHot,
    required this.title,
    required this.live,
    required this.info,
    required this.alarm,
    required this.dim,
    required this.onFill,
    this.glass = false,
    this.soft = false,
  });

  final bool isDark;

  /// Glass theme: rounded translucent panels over the sky photo, no CRT.
  final bool glass;

  /// Soft modern dark theme: clean rounded cards, no CRT or HUD brackets.
  final bool soft;
  final Color bg;
  final Color surface;

  /// Body text colour.
  final Color text;
  final Color primary;
  final Color primaryHot;
  final Color title;
  final Color live;
  final Color info;
  final Color alarm;
  final Color dim;

  /// Text drawn on top of a filled `primary`/`primaryHot` shape.
  final Color onFill;

  /// AMOLED dark (default). Values from spec section 2.2.
  static const dark = HudColors(
    isDark: true,
    bg: Color(0xFF000000),
    surface: Color(0xFF0A0703),
    text: Color(0xE6FFB000), // primary at 90%
    primary: Color(0xFFFFB000),
    primaryHot: Color(0xFFFF6A00),
    title: Color(0xFFFFD54A),
    live: Color(0xFF39FF88),
    info: Color(0xFF00E5C8),
    alarm: Color(0xFFE5262B),
    dim: Color(0xFF7A5A12),
    onFill: Color(0xFF000000),
  );

  /// Light mode. The spec's light amber/orange/teal/green/title failed WCAG AA
  /// on the paper colours (e.g. #E58A00 was 2.2:1), so they are darkened here.
  /// Every text token is >= 4.5:1 on both `bg` and `surface`.
  static const light = HudColors(
    isDark: false,
    bg: Color(0xFFFFF3DC),
    surface: Color(0xFFFFE9C2),
    text: Color(0xFF2A1600),
    primary: Color(0xFF9A5800), // spec #E58A00 (2.2:1) -> 4.7:1
    primaryHot: Color(0xFFB03E00), // spec #D14F00 (3.7:1) -> 5.0:1
    title: Color(0xFF9C4F00), // spec #B35F00 (3.9:1) -> 5.0:1
    live: Color(0xFF0A7A3E), // spec #0E8F4A (3.5:1) -> 4.6:1
    info: Color(0xFF006B5E), // spec #007F70 (4.1:1) -> 5.4:1
    alarm: Color(0xFFC8161C),
    dim: Color(0xFF7A5A2E),
    onFill: Color(0xFFFFF3DC),
  );

  /// Glass: sky-blue frosted panels over a photo. Text is white with a
  /// soft dark shadow so it stays readable on bright clouds.
  static const glassSky = HudColors(
    isDark: true,
    glass: true,
    bg: Color(0xFF1C6FC4),
    surface: Color(0x990E4886), // deep-blue pane, see ChamferFramePainter
    text: Color(0xFFFFFFFF),
    primary: Color(0xFFE6F4FF),
    primaryHot: Color(0xFF8FDBFF),
    title: Color(0xFFFFFFFF),
    live: Color(0xFFB4FF94),
    info: Color(0xFFD2EFFF),
    alarm: Color(0xFFFF8A8A),
    dim: Color(0xFFC3DDF2),
    onFill: Color(0xFF0A3A6B),
  );

  /// Slate: calm modern dark mode (Regain + HabitNow style), rounded cards,
  /// high-contrast text, no CRT layer. Every text token >= 4.5:1 on surface.
  static const slate = HudColors(
    isDark: true,
    soft: true,
    bg: Color(0xFF0D1117),
    surface: Color(0xFF161D27),
    text: Color(0xFFE6EDF3),
    primary: Color(0xFF6CB6FF),
    primaryHot: Color(0xFFFF8A3D),
    title: Color(0xFFF3F6FA),
    live: Color(0xFF4ADE80),
    info: Color(0xFF56D4DD),
    alarm: Color(0xFFFF6B6B),
    dim: Color(0xFF8B949E),
    onFill: Color(0xFF0B1117),
  );

  /// Screen base under the panels: transparent in glass so the photo
  /// shows through.
  Color get canvas => glass ? const Color(0x00000000) : bg;

  /// Rail, header, bottom bar, sheets and dialogs. Glass: a deeper blue
  /// frosted pane so these read as a layer above the photo.
  Color get chrome => glass
      ? const Color(0xB3135A9E)
      : (soft ? surface : (isDark ? bg : surface));

  /// Text field background.
  Color get field =>
      glass ? const Color(0x4D0A3A6B) : (soft ? const Color(0xFF0A0E14) : bg);

  static HudColors of(BuildContext context) => HudTheme.of(context).colors;
}

/// Spacing scale (4 px base). Spec 15.2.
abstract final class Sp {
  static const double s1 = 4,
      s2 = 8,
      s3 = 12,
      s4 = 16,
      s5 = 24,
      s6 = 32,
      s7 = 48,
      s8 = 64;
}

/// Stroke widths. Spec 15.2.
abstract final class Stroke {
  static const double hairline = 1, normal = 1.5, heavy = 2.5;
}

/// Chamfer sizes. Spec 15.2.
abstract final class Chamfer {
  static const double s = 6, m = 10, l = 16;
}

/// Space to leave under the last item of a scrolling screen, so the phone's
/// floating bar never covers it.
double bottomInset(BuildContext context) => HudTheme.of(context).compact
    ? 104 + MediaQuery.paddingOf(context).bottom
    : Sp.s6;

/// Layout breakpoint between phone and desktop shells.
const double kWideBreakpoint = 840;

/// Light/dark + layout density, available to every widget.
class HudTheme extends InheritedWidget {
  const HudTheme({
    super.key,
    required this.colors,
    required this.compact,
    this.cleanFont = false,
    required super.child,
  });

  final HudColors colors;

  /// True on phone-width layouts (smaller type, bigger touch targets).
  final bool compact;

  /// True to use a clean sans-serif font for body copy and notes.
  final bool cleanFont;

  static HudTheme of(BuildContext context) {
    final t = context.dependOnInheritedWidgetOfExactType<HudTheme>();
    assert(t != null, 'No HudTheme above this widget');
    return t!;
  }

  @override
  bool updateShouldNotify(HudTheme old) =>
      old.colors != colors ||
      old.compact != compact ||
      old.cleanFont != cleanFont;
}
