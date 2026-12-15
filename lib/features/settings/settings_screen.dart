import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../app/settings.dart';
import '../../l10n/strings.dart';
import '../../theme/crt_settings.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../theme/glow.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_panel.dart';
import 'data_panel.dart';
import 'display_preview.dart';
import 'more_panels.dart';

/// One searchable block of the settings screen.
class _Section {
  const _Section(this.keywords, this.build);

  /// Upper-case words the search matches (titles, row labels, synonyms).
  final List<String> keywords;
  final Widget Function(int stagger) build;

  bool matches(String q) => keywords.any((k) => k.contains(q));
}

/// Settings: every category, with a search filter on top. Changes apply
/// live; DISPLAY shows a live preview of both themes.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _search = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppSettingsScope.of(context);
    final t = HudType.of(context);
    final c = HudColors.of(context);
    final compact = HudTheme.of(context).compact;
    final gap = compact ? Sp.s3 : Sp.s4;

    Widget row(String label, Widget control, {String? hint}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: Sp.s2),
      child: Wrap(
        spacing: Sp.s4,
        runSpacing: Sp.s2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 180,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HudText(label, style: t.label),
                if (hint != null) HudText(hint, style: t.caption),
              ],
            ),
          ),
          control,
        ],
      ),
    );

    final sections = <_Section>[
      _Section(
        [
          S.display,
          S.themeLabel,
          S.crtIntensity,
          S.reducedMotion,
          'SHAKE',
          'CRT',
          'THEME',
          'DARK',
          'GLASS',
          'SKY',
          'SLATE',
          'READABLE',
          'FONT',
          'LIGHT',
          'MOTION',
          S.preview,
        ],
        (i) => HudPanel(
          title: S.display,
          lamp: LampState.live,
          staggerIndex: i,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              row(
                S.themeLabel,
                HudSegmented<ThemePref>(
                  options: const {
                    ThemePref.dark: S.themeDark,
                    ThemePref.slate: S.themeSlate,
                    ThemePref.light: S.themeLight,
                    ThemePref.system: S.themeSystem,
                    ThemePref.glass: S.themeGlass,
                  },
                  selected: s.theme,
                  onChanged: (v) => s.theme = v,
                ),
              ),
              row(
                S.crtIntensity,
                HudSegmented<CrtIntensity>(
                  options: const {
                    CrtIntensity.off: S.crtOff,
                    CrtIntensity.low: S.crtLow,
                    CrtIntensity.medium: S.crtMed,
                    CrtIntensity.full: S.crtFull,
                  },
                  selected: s.crt,
                  onChanged: (v) => s.crt = v,
                ),
              ),
              if (s.degradeNote != null)
                HudText(
                  '[!] ${s.degradeNote}',
                  style: t.caption,
                  color: c.primaryHot,
                ),
              row(
                S.cleanFont,
                HudToggle(
                  value: s.cleanFont || s.theme == ThemePref.slate,
                  semanticLabel: S.cleanFont,
                  onChanged: (v) => s.cleanFont = v,
                ),
                hint: S.cleanFontHint,
              ),
              row(
                S.reducedMotion,
                HudToggle(
                  value: s.reducedMotion,
                  semanticLabel: S.reducedMotion,
                  onChanged: (v) => s.reducedMotion = v,
                ),
                hint: S.reducedMotionHint,
              ),
              const ShakeRow(),
              const SizedBox(height: Sp.s3),
              const DisplayPreview(),
            ],
          ),
        ),
      ),
      _Section([
        S.audio,
        'SOUND',
        'VOLUME',
      ], (i) => AudioPanel(staggerIndex: i)),
      _Section([
        S.notifications,
        S.notifyHabits,
        S.notifyTasks,
        S.notifyTimer,
        S.notifySummary,
        S.notifyNudge,
        'REMINDER',
        'ALERT',
      ], (i) => NotificationsPanel(staggerIndex: i)),
      _Section([
        S.habitsCat,
        'WEEK',
        'BACKFILL',
        'HABIT',
      ], (i) => HabitsSettingsPanel(staggerIndex: i)),
      _Section([
        S.attendanceCat,
        'TARGET',
        'OFF DAYS',
        'ATTENDANCE',
      ], (i) => AttendanceSettingsPanel(staggerIndex: i)),
      _Section([
        S.data,
        S.exportData,
        S.importData,
        S.optimizeStorage,
        'BACKUP',
        'STORAGE',
        'OFFLINE',
        'COMPACT',
        'JSON',
      ], (i) => DataPanel(staggerIndex: i)),
      _Section([
        S.sync,
        'GOOGLE',
        'GMAIL',
        'DRIVE',
        'LOGIN',
        'OAUTH',
      ], (i) => SyncPanel(staggerIndex: i)),
      _Section([
        S.reset,
        S.resetSettings,
        S.wipeData,
        'DELETE',
        'DEFAULT',
      ], (i) => ResetPanel(staggerIndex: i)),
      _Section(
        [S.showcaseTitle],
        (i) => HudPanel(
          title: S.showcaseTitle,
          staggerIndex: i,
          child: Align(
            alignment: Alignment.centerLeft,
            child: HudButton.secondary(
              label: S.showcaseTitle,
              onPressed: () => context.go('/settings/showcase'),
            ),
          ),
        ),
      ),
      _Section([
        S.about,
        S.appName,
        'VERSION',
      ], (i) => AboutPanel(staggerIndex: i)),
    ];
    final q = _q.trim().toUpperCase();
    final shown = q.isEmpty
        ? sections
        : sections.where((x) => x.matches(q)).toList();

    return ListView(
      key: const PageStorageKey('settings'),
      padding: EdgeInsets.all(compact ? Sp.s3 : Sp.s5),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: HudTextField(
                label: S.searchSettings,
                hint: S.searchSettingsHint,
                controller: _search,
                onChanged: (v) => setState(() => _q = v),
              ),
            ),
            if (_q.isNotEmpty) ...[
              const SizedBox(width: Sp.s3),
              HudButton.secondary(
                label: S.clearSearch,
                onPressed: () => setState(() {
                  _search.clear();
                  _q = '';
                }),
              ),
            ],
          ],
        ),
        SizedBox(height: gap),
        if (shown.isEmpty)
          Semantics(
            liveRegion: true,
            child: HudText(
              '[?] ${S.noSettingsMatch}',
              style: t.label,
              color: c.dim,
            ),
          ),
        for (var i = 0; i < shown.length; i++) ...[
          if (i > 0) SizedBox(height: gap),
          shown[i].build(q.isEmpty ? i : 0),
        ],
      ],
    );
  }
}
