import 'package:flutter/widgets.dart';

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

enum _SettingsTab { general, tracking, alerts, more }

/// One searchable block of the settings screen.
class _Section {
  const _Section(this.tab, this.keywords, this.build);

  final _SettingsTab tab;

  /// Upper-case words the search matches (titles, row labels, synonyms).
  final List<String> keywords;
  final Widget Function(int stagger) build;

  bool matches(String q) => keywords.any((k) => k.contains(q));
}

/// Settings: clean 4-tab layout with Gmail Sync, Theme, and Sound right up
/// front, plus instant search across every option.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _search = TextEditingController();
  String _q = '';
  _SettingsTab _tab = _SettingsTab.general;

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
      // ---- GENERAL: Gmail Sync, Appearance, Sound ----
      _Section(
        _SettingsTab.general,
        [S.sync, 'GOOGLE', 'GMAIL', 'DRIVE', 'LOGIN', 'OAUTH', 'ACCOUNT'],
        (i) => SyncPanel(staggerIndex: i),
      ),
      _Section(
        _SettingsTab.general,
        [
          S.display,
          S.themeLabel,
          'THEME',
          'DARK',
          'GLASS',
          'AZURE',
          'SLATE',
          'READABLE',
          'FONT',
          'LIGHT',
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
                S.cleanFont,
                HudToggle(
                  value: s.cleanFont || s.theme == ThemePref.slate,
                  semanticLabel: S.cleanFont,
                  onChanged: (v) => s.cleanFont = v,
                ),
                hint: S.cleanFontHint,
              ),
              const SizedBox(height: Sp.s2),
              const DisplayPreview(),
            ],
          ),
        ),
      ),
      _Section(
        _SettingsTab.general,
        [S.audio, 'SOUND', 'VOLUME'],
        (i) => AudioPanel(staggerIndex: i),
      ),

      // ---- TRACKING: Habits & Attendance ----
      _Section(
        _SettingsTab.tracking,
        [S.habitsCat, 'WEEK', 'BACKFILL', 'HABIT'],
        (i) => HabitsSettingsPanel(staggerIndex: i),
      ),
      _Section(
        _SettingsTab.tracking,
        [S.attendanceCat, 'TARGET', 'OFF DAYS', 'ATTENDANCE'],
        (i) => AttendanceSettingsPanel(staggerIndex: i),
      ),

      // ---- ALERTS: Notifications ----
      _Section(
        _SettingsTab.alerts,
        [
          S.notifications,
          S.notifyHabits,
          S.notifyTasks,
          S.notifyTimer,
          S.notifySummary,
          S.notifyNudge,
          'REMINDER',
          'ALERT',
        ],
        (i) => NotificationsPanel(staggerIndex: i),
      ),

      // ---- DATA & MORE: Backup, Effects, Reset, About ----
      _Section(
        _SettingsTab.more,
        [
          S.data,
          S.exportData,
          S.importData,
          S.optimizeStorage,
          'BACKUP',
          'STORAGE',
          'OFFLINE',
          'COMPACT',
          'JSON',
        ],
        (i) => DataPanel(staggerIndex: i),
      ),
      _Section(
        _SettingsTab.more,
        [S.settingsEffects, S.crtIntensity, S.reducedMotion, 'SHAKE', 'CRT', 'MOTION'],
        (i) => HudPanel(
          title: S.settingsEffects,
          staggerIndex: i,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
                S.reducedMotion,
                HudToggle(
                  value: s.reducedMotion,
                  semanticLabel: S.reducedMotion,
                  onChanged: (v) => s.reducedMotion = v,
                ),
                hint: S.reducedMotionHint,
              ),
              const ShakeRow(),
            ],
          ),
        ),
      ),
      _Section(
        _SettingsTab.more,
        [S.reset, S.resetSettings, S.wipeData, 'DELETE', 'DEFAULT'],
        (i) => ResetPanel(staggerIndex: i),
      ),
      _Section(
        _SettingsTab.more,
        [S.about, S.appName, 'VERSION'],
        (i) => AboutPanel(staggerIndex: i),
      ),
    ];

    final q = _q.trim().toUpperCase();
    final shown = q.isEmpty
        ? sections.where((x) => x.tab == _tab).toList()
        : sections.where((x) => x.matches(q)).toList();

    return ListView(
      key: const PageStorageKey('settings'),
      padding: EdgeInsets.all(
        compact ? Sp.s3 : Sp.s5,
      ).copyWith(bottom: bottomInset(context)),
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: HudSegmented<_SettingsTab>(
            options: const {
              _SettingsTab.general: S.settingsTabGeneral,
              _SettingsTab.tracking: S.settingsTabTracking,
              _SettingsTab.alerts: S.settingsTabAlerts,
              _SettingsTab.more: S.settingsTabMore,
            },
            selected: _tab,
            onChanged: (v) => setState(() {
              _tab = v;
              if (_q.isNotEmpty) {
                _search.clear();
                _q = '';
              }
            }),
          ),
        ),
        SizedBox(height: gap),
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
