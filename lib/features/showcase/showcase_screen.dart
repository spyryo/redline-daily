import 'package:flutter/widgets.dart';

import '../../app/settings.dart';
import '../../l10n/strings.dart';
import '../../theme/crt_settings.dart';
import '../../theme/glow.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_dialog.dart';
import '../../widgets/hud_panel.dart';

/// Stage 1 theme showcase: every base widget in both themes.
class ShowcaseScreen extends StatefulWidget {
  const ShowcaseScreen({super.key});

  @override
  State<ShowcaseScreen> createState() => _ShowcaseScreenState();
}

class _ShowcaseScreenState extends State<ShowcaseScreen> {
  bool _toggle = true;
  bool _check = false;
  int _count = 3;
  double _slider = 0.6;
  String _seg = S.segDay;
  final _chips = <String>{S.chipDaily};
  String _name = '';

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final compact = HudTheme.of(context).compact;
    final settings = AppSettingsScope.of(context);
    final gap = compact ? Sp.s3 : Sp.s4;
    var i = 0;

    Widget panel(
      String title,
      Widget child, {
      LampState lamp = LampState.idle,
    }) => HudPanel(title: title, lamp: lamp, staggerIndex: i++, child: child);

    final sections = <Widget>[
      // Header + theme controls
      Wrap(
        spacing: Sp.s4,
        runSpacing: Sp.s3,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          HudText(S.appName, style: t.h1),
          HudSegmented<bool>(
            options: const {true: S.themeDark, false: S.themeLight},
            selected: settings.theme != ThemePref.light,
            onChanged: (v) =>
                settings.theme = v ? ThemePref.dark : ThemePref.light,
          ),
          HudText(S.crtLabel, style: t.caption),
          HudSegmented<CrtIntensity>(
            options: const {
              CrtIntensity.off: S.crtOff,
              CrtIntensity.low: S.crtLow,
              CrtIntensity.medium: S.crtMed,
              CrtIntensity.full: S.crtFull,
            },
            selected: settings.crt,
            onChanged: (v) => settings.crt = v,
          ),
        ],
      ),
      HudText(S.showcaseCaption, style: t.caption),

      panel(
        S.typeScale,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HudText('A', style: t.display),
            HudText('24:13', style: t.numberBig, color: c.live),
            HudText('H1 // TITLE', style: t.h1),
            HudText('H2 // SECTION', style: t.h2),
            HudText('LABEL // FIELD', style: t.label),
            HudText(
              'Body text is shown as typed: 0123456789 %/:.,-+#@()[]<>_',
              style: t.body,
              upper: false,
            ),
            HudText('CAPTION // META', style: t.caption),
          ],
        ),
        lamp: LampState.live,
      ),

      panel(
        S.colours,
        Wrap(
          spacing: Sp.s2,
          runSpacing: Sp.s2,
          children: [
            for (final (n, col) in [
              ('PRIMARY', c.primary),
              ('HOT', c.primaryHot),
              ('TITLE', c.title),
              ('LIVE', c.live),
              ('INFO', c.info),
              ('ALARM', c.alarm),
              ('DIM', c.dim),
            ])
              _Swatch(name: n, color: col),
          ],
        ),
      ),

      panel(
        S.buttons,
        Wrap(
          spacing: Sp.s3,
          runSpacing: Sp.s3,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            HudButton(label: S.primary, onPressed: () {}),
            HudButton.secondary(label: S.secondary, onPressed: () {}),
            HudButton.danger(label: S.danger, onPressed: () {}),
            const HudButton(label: S.disabled, onPressed: null),
            HoldToConfirmButton(
              label: S.holdToDelete,
              onConfirmed: () =>
                  showHudToast(context, S.holdToDelete, error: true),
            ),
            HudButton.secondary(
              label: S.openDialog,
              onPressed: () => showHudDialog<void>(
                context: context,
                title: S.dialogTitle,
                body: HudText(S.dialogBody, style: t.body),
                actions: [
                  Builder(
                    builder: (ctx) => HudButton.secondary(
                      label: S.secondary,
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ),
                  Builder(
                    builder: (ctx) => HudButton.danger(
                      label: S.confirm,
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ),
                ],
              ),
            ),
            HudButton.secondary(
              label: S.showToast,
              onPressed: () => showHudToast(
                context,
                S.habitLogged,
                actionLabel: S.undo,
                onAction: () {},
              ),
            ),
          ],
        ),
      ),

      panel(
        S.inputs,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HudTextField(
              label: S.habitName,
              hint: S.habitNameHint,
              error: _name.isEmpty ? S.errorRequired : null,
              onChanged: (v) => setState(() => _name = v),
            ),
            SizedBox(height: gap),
            Wrap(
              spacing: Sp.s5,
              runSpacing: Sp.s3,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    HudToggle(
                      value: _toggle,
                      semanticLabel: S.toggleSound,
                      onChanged: (v) => setState(() => _toggle = v),
                    ),
                    const SizedBox(width: Sp.s2),
                    HudText(S.toggleSound, style: t.label),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    HudCheckbox(
                      value: _check,
                      semanticLabel: S.checkHabit,
                      onChanged: (v) => setState(() => _check = v),
                    ),
                    HudText(S.checkHabit, style: t.label),
                  ],
                ),
                HudSegmented<String>(
                  options: const {
                    S.segDay: S.segDay,
                    S.segWeek: S.segWeek,
                    S.segMonth: S.segMonth,
                  },
                  selected: _seg,
                  onChanged: (v) => setState(() => _seg = v),
                ),
              ],
            ),
            SizedBox(height: gap),
            Wrap(
              spacing: Sp.s2,
              runSpacing: Sp.s2,
              children: [
                for (final ch in [S.chipDaily, S.chipMwf, S.chip3w])
                  HudChip(
                    label: ch,
                    selected: _chips.contains(ch),
                    onTap: () => setState(
                      () => _chips.contains(ch)
                          ? _chips.remove(ch)
                          : _chips.add(ch),
                    ),
                  ),
              ],
            ),
            SizedBox(height: gap),
            HudText(S.sliderLabel, style: t.label),
            HudSlider(
              value: _slider,
              semanticLabel: S.sliderLabel,
              onChanged: (v) => setState(() => _slider = v),
            ),
            SizedBox(height: gap),
            HudText(S.countLabel, style: t.label),
            CountStepper(
              value: _count,
              target: 5,
              label: S.countLabel,
              onChanged: (v) => setState(() => _count = v),
            ),
          ],
        ),
      ),

      panel(
        S.progress,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HudText('${S.doneLabel} 4/6', style: t.label),
            const SizedBox(height: Sp.s2),
            const SegmentedBar(value: 4 / 6),
            SizedBox(height: gap),
            HudText(S.attendanceLow, style: t.label, color: c.alarm),
            const SizedBox(height: Sp.s2),
            const SegmentedBar(value: 0.68, alarm: true, marker: 0.75),
            SizedBox(height: gap),
            const HudLoading(text: S.loading),
          ],
        ),
        lamp: LampState.live,
      ),

      HudPanel.hero(
        title: S.panelHero,
        staggerIndex: i++,
        child: Row(
          children: [
            HudText('A', style: t.display),
            const SizedBox(width: Sp.s5),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HudText(S.heroScore, style: t.label),
                  const SizedBox(height: Sp.s2),
                  const SegmentedBar(value: 0.72, segments: 10),
                ],
              ),
            ),
          ],
        ),
      ),

      HudPanel.alarm(
        title: S.panelAlarm,
        staggerIndex: i++,
        child: HudText(S.alarmBody, style: t.body, color: c.alarm),
      ),

      panel(
        S.panelFlat,
        HudPanel.flat(child: HudText(S.flatBody, style: t.body)),
      ),

      panel(
        S.glyphs,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HudText('abcdefghijklmnopqrstuvwxyz', style: t.body, upper: false),
            HudText('ABCDEFGHIJKLMNOPQRSTUVWXYZ', style: t.body, upper: false),
            HudText(
              '0123456789 % / : . , - + # @ ( ) [ ] < > _ ! ? * = &',
              style: t.body,
              upper: false,
            ),
            const SizedBox(height: Sp.s2),
            HudText(S.glyphNote, style: t.caption),
          ],
        ),
      ),
    ];

    return ListView.separated(
      key: const PageStorageKey('showcase'),
      padding: EdgeInsets.all(compact ? Sp.s3 : Sp.s5),
      itemCount: sections.length,
      separatorBuilder: (_, _) => SizedBox(height: gap),
      itemBuilder: (_, idx) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: sections[idx],
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.name, required this.color});
  final String name;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 96,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(height: 24, color: color),
          const SizedBox(height: Sp.s1),
          HudText(
            name,
            style: HudType.of(context).caption,
            color: color,
            glow: GlowLevel.g1,
          ),
        ],
      ),
    );
  }
}
