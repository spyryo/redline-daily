import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../app/settings.dart';
import '../../domain/repeat_rule.dart' show weekdayNames;
import '../../l10n/strings.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../theme/glow.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_panel.dart';
import '../habits/habit_row.dart' show MiniStepper;

Widget _row(
  BuildContext context,
  String label,
  Widget control, {
  String? hint,
}) {
  final t = HudType.of(context);
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: Sp.s2),
    child: Wrap(
      spacing: Sp.s4,
      runSpacing: Sp.s2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 200,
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
}

/// Shake amplitude (lives in the DISPLAY category).
class ShakeRow extends StatelessWidget {
  const ShakeRow({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppSettingsScope.of(context);
    return _row(
      context,
      S.shake,
      HudSegmented<ShakeLevel>(
        options: const {
          ShakeLevel.off: S.shakeOff,
          ShakeLevel.low: S.shakeLow,
          ShakeLevel.high: S.shakeHigh,
        },
        selected: s.shake,
        onChanged: (v) => s.shake = v,
      ),
    );
  }
}

class AudioPanel extends StatelessWidget {
  const AudioPanel({super.key, this.staggerIndex = 0});
  final int staggerIndex;
  @override
  Widget build(BuildContext context) {
    final s = AppSettingsScope.of(context);
    final t = HudType.of(context);
    return HudPanel(
      title: S.audio,
      staggerIndex: staggerIndex,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _row(
            context,
            S.soundFx,
            HudToggle(
              value: s.soundOn,
              semanticLabel: S.soundFx,
              onChanged: (v) => s.soundOn = v,
            ),
          ),
          _row(
            context,
            S.volume,
            SizedBox(
              width: 260,
              child: Row(
                children: [
                  Expanded(
                    child: HudSlider(
                      value: s.volume,
                      semanticLabel: S.volume,
                      onChanged: s.soundOn ? (v) => s.volume = v : null,
                    ),
                  ),
                  const SizedBox(width: Sp.s2),
                  HudText(
                    '${(s.volume * 100).round()}'.padLeft(3),
                    style: t.label,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class HabitsSettingsPanel extends StatelessWidget {
  const HabitsSettingsPanel({super.key, this.staggerIndex = 0});
  final int staggerIndex;
  @override
  Widget build(BuildContext context) {
    final s = AppSettingsScope.of(context);
    return HudPanel(
      title: S.habitsCat,
      staggerIndex: staggerIndex,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _row(
            context,
            S.weekStart,
            HudSegmented<int>(
              options: const {
                DateTime.monday: 'MON',
                DateTime.saturday: 'SAT',
                DateTime.sunday: 'SUN',
              },
              selected: s.weekStart,
              onChanged: (v) => s.weekStart = v,
            ),
          ),
          _row(
            context,
            S.backfillDays,
            MiniStepper(
              value: s.backfillDays,
              target: 365,
              label: S.backfillDays,
              format: (v) => '$v'.padLeft(3, '0'),
              onChanged: (v) => s.backfillDays = v,
            ),
          ),
        ],
      ),
    );
  }
}

class AttendanceSettingsPanel extends StatelessWidget {
  const AttendanceSettingsPanel({super.key, this.staggerIndex = 0});
  final int staggerIndex;
  @override
  Widget build(BuildContext context) {
    final s = AppSettingsScope.of(context);
    final c = HudColors.of(context);
    final t = HudType.of(context);
    return HudPanel(
      title: S.attendanceCat,
      staggerIndex: staggerIndex,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _row(
            context,
            S.offDays,
            Wrap(
              spacing: Sp.s1,
              runSpacing: Sp.s1,
              children: [
                for (var d = 1; d <= 7; d++)
                  HudChip(
                    label: weekdayNames[d - 1],
                    selected: s.offDays.contains(d),
                    onTap: () => s.offDays = s.offDays.contains(d)
                        ? ({...s.offDays}..remove(d))
                        : {...s.offDays, d},
                  ),
              ],
            ),
          ),
          _row(
            context,
            S.targetPercent,
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                MiniStepper(
                  value: s.targetPercent,
                  target: 100,
                  step: 5,
                  label: S.targetPercent,
                  format: (v) => '$v%',
                  onChanged: (v) => s.targetPercent = v.clamp(5, 100),
                ),
                const SizedBox(width: Sp.s3),
                HudText(
                  S.formula,
                  style: t.caption,
                  color: c.dim,
                  glow: GlowLevel.none,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Reminder toggles and the optional daily summary time.
class NotificationsPanel extends StatelessWidget {
  const NotificationsPanel({super.key, this.staggerIndex = 0});
  final int staggerIndex;

  @override
  Widget build(BuildContext context) {
    final s = AppSettingsScope.of(context);
    final t = HudType.of(context);
    final android = defaultTargetPlatform == TargetPlatform.android;
    Widget toggle(String label, bool v, ValueChanged<bool> f, {String? hint}) =>
        _row(
          context,
          label,
          HudToggle(value: v, semanticLabel: label, onChanged: f),
          hint: hint,
        );
    String hhmm(int m) =>
        '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
    final summary = s.summaryMinute;
    final nudge = s.nudgeMinute;
    return HudPanel(
      title: S.notifications,
      staggerIndex: staggerIndex,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          toggle(
            S.notifyHabits,
            s.notifyHabits,
            (v) => s.notifyHabits = v,
            hint: S.notifyHint,
          ),
          toggle(S.notifyTasks, s.notifyTasks, (v) => s.notifyTasks = v),
          toggle(S.notifyTimer, s.notifyTimer, (v) => s.notifyTimer = v),
          toggle(
            S.notifyRecaps,
            s.notifyRecaps,
            (v) => s.notifyRecaps = v,
            hint: S.notifyRecapsHint,
          ),
          toggle(
            S.notifySummary,
            summary != null,
            (v) => s.summaryMinute = v ? 8 * 60 : null,
            hint: S.notifySummaryHint,
          ),
          if (summary != null)
            _row(
              context,
              '',
              MiniStepper(
                value: summary,
                target: 1439,
                step: 15,
                label: S.notifySummary,
                format: hhmm,
                onChanged: (v) => s.summaryMinute = v.clamp(0, 1425),
              ),
            ),
          toggle(
            S.notifyNudge,
            nudge != null,
            (v) => s.nudgeMinute = v ? 20 * 60 : null,
            hint: S.notifyNudgeHint,
          ),
          if (nudge != null)
            _row(
              context,
              '',
              MiniStepper(
                value: nudge,
                target: 1439,
                step: 15,
                label: S.notifyNudge,
                format: hhmm,
                onChanged: (v) => s.nudgeMinute = v.clamp(0, 1425),
              ),
            ),
          const SizedBox(height: Sp.s2),
          HudText(
            android ? S.notifyAndroidNote : S.notifyWindowsNote,
            style: t.caption,
          ),
        ],
      ),
    );
  }
}

class AboutPanel extends StatelessWidget {
  const AboutPanel({super.key, this.staggerIndex = 0});
  final int staggerIndex;

  @override
  Widget build(BuildContext context) {
    final t = HudType.of(context);
    return HudPanel(
      title: S.about,
      staggerIndex: staggerIndex,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HudText('${S.appName} ${S.version}', style: t.h2),
          const SizedBox(height: Sp.s1),
          HudText(S.aboutBody, style: t.caption),
        ],
      ),
    );
  }
}
