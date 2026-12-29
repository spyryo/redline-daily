import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/settings.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/dates.dart';
import '../../l10n/strings.dart';
import '../../theme/glow.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/habit_glyphs.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_icons.dart';
import '../../widgets/hud_panel.dart';
import '../../widgets/interactive.dart';
import '../../widgets/note_lines.dart';
import '../../theme/chamfer.dart';
import 'habit_actions.dart';
import 'habit_editor.dart';
import 'habit_providers.dart';
import 'habit_row.dart' show HabitControl;

/// Phone: the detail view as a pushed page.
class HabitDetailPage extends StatelessWidget {
  const HabitDetailPage({super.key, required this.habitId});
  final String habitId;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(Sp.s3).copyWith(bottom: bottomInset(context)),
    children: [
      Align(
        alignment: Alignment.centerLeft,
        child: HudButton.secondary(
          label: '< ${S.back}',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      const SizedBox(height: Sp.s3),
      HabitDetail(
        habitId: habitId,
        onGone: () => Navigator.of(context).maybePop(),
      ),
    ],
  );
}

/// Heatmap, streaks, rates, backfill history and actions (spec 16.3).
class HabitDetail extends ConsumerWidget {
  const HabitDetail({super.key, required this.habitId, this.onGone});
  final String habitId;

  /// Called after the habit is deleted.
  final VoidCallback? onGone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(habitViewProvider(habitId));
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final compact = HudTheme.of(context).compact;
    final gap = compact ? Sp.s3 : Sp.s4;
    if (v == null) {
      return HudPanel.flat(child: HudText(S.selectHabit, style: t.caption));
    }
    final h = v.habit;
    final accent = accentColor(c, h.accent);
    final s = v.streak;
    final backfill = AppSettingsScope.of(context).backfillDays;
    String pct(double? r) =>
        r == null ? '--' : '${(r * 100).round().toString().padLeft(3)}%';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HudPanel.hero(
          title: h.archived ? S.habitsArchive : S.habitsToday,
          lamp: v.doneToday ? LampState.live : LampState.idle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  GlyphIcon(
                    habitGlyph(h.icon),
                    color: accent,
                    size: 40,
                    glow: GlowLevel.g2,
                  ),
                  const SizedBox(width: Sp.s4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        HudText(h.name, style: t.h1, upper: false, maxLines: 2),
                        HudText(
                          [
                            v.rule.label,
                            if (h.endDate case final end?)
                              v.today.isAfter(end)
                                  ? S.endedOn(end.key)
                                  : S.endsOn(end.key),
                          ].join('  //  '),
                          style: t.caption,
                        ),
                      ],
                    ),
                  ),
                  if (!h.archived) HabitControl(view: v),
                ],
              ),
              if (h.note != null) ...[
                const SizedBox(height: Sp.s2),
                NoteLines(h.note),
              ],
              const SizedBox(height: Sp.s4),
              Wrap(
                spacing: Sp.s3,
                runSpacing: Sp.s3,
                children: [
                  HudButton.secondary(
                    label: S.edit,
                    onPressed: () => openHabitEditor(context, habit: h),
                  ),
                  HudButton.secondary(
                    label: h.archived ? S.restore : S.archive,
                    onPressed: () async {
                      await ref
                          .read(habitRepositoryProvider)
                          .setArchived(h.id!, !h.archived);
                      if (context.mounted) {
                        showHudToast(
                          context,
                          h.archived ? S.habitRestored : S.habitArchived,
                        );
                      }
                    },
                  ),
                  HudButton.danger(
                    label: S.delete,
                    onPressed: () async {
                      if (await confirmDeleteHabit(context, ref, h)) {
                        onGone?.call();
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        SizedBox(height: gap),
        HudPanel(
          title: S.streak,
          lamp: s.current > 0 ? LampState.live : LampState.idle,
          staggerIndex: 1,
          child: Wrap(
            spacing: Sp.s6,
            runSpacing: Sp.s3,
            children: [
              _Stat(
                label: S.current,
                value: '${s.current}${s.unit}',
                color: c.live,
              ),
              _Stat(
                label: S.best,
                value: '${s.best}${s.unit}',
                color: c.primary,
              ),
              for (final d in [7, 30, 90])
                _Stat(
                  label: '${S.rate} ${d}D',
                  value: pct(v.history.completionRate(v.today, d)),
                  color: c.info,
                ),
            ],
          ),
        ),
        SizedBox(height: gap),
        HudPanel(
          title: S.heatmap,
          staggerIndex: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Heatmap(view: v, backfillDays: backfill),
              const SizedBox(height: Sp.s2),
              HudText(
                '${S.backfillHint}  ${S.backfillLimit(backfill)}',
                style: t.caption,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.color});
  final String label, value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = HudType.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        HudText(label, style: t.caption),
        HudText(value, style: t.h2, color: color, glow: GlowLevel.g2),
      ],
    );
  }
}

/// 12 weeks x 7 days. Tap a day inside the backfill window to mark or
/// unmark it (check goals toggle; count/timed goals toggle between 0 and
/// the target).
class _Heatmap extends ConsumerWidget {
  const _Heatmap({required this.view, required this.backfillDays});
  final HabitView view;
  final int backfillDays;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final ws = ref.watch(weekStartProvider);
    final today = view.today;
    final first = today.startOfWeek(ws).addDays(-7 * 11);
    final editableFrom = today.addDays(-backfillDays);
    final accent = accentColor(c, view.habit.accent);
    final compact = HudTheme.of(context).compact;
    final cell = compact ? 20.0 : 22.0;

    Widget dayCell(LocalDate d) {
      final e = view.entries[d];
      final future = d.isAfter(today);
      final before = d.isBefore(view.habit.startDate);
      final due = view.history.isDueOn(d);
      final done = e?.completed ?? false;
      final partial = !done && (e?.value ?? 0) > 0;
      final editable =
          !future &&
          !before &&
          !d.isBefore(editableFrom) &&
          !view.habit.archived;
      final fill = done
          ? accent
          : partial
          ? accent.withValues(alpha: 0.35)
          : c.bg.withValues(alpha: 0);
      final frame = future || before
          ? c.dim.withValues(alpha: 0.2)
          : due
          ? c.primary.withValues(alpha: 0.5)
          : c.dim.withValues(alpha: 0.35);
      final box = Container(
        width: cell,
        height: cell,
        margin: const EdgeInsets.all(1.5),
        decoration: ShapeDecoration(
          color: fill,
          shape: ChamferedBorder(
            cut: 3,
            corners: Corners.topLeftOnly,
            side: BorderSide(
              color: d == today ? c.title : frame,
              width: d == today ? Stroke.normal : Stroke.hairline,
            ),
          ),
        ),
      );
      if (!editable) return box;
      return Interactive(
        semanticLabel: '${d.key} ${done ? S.done : ''}',
        toggled: done,
        corners: Corners.topLeftOnly,
        cut: 3,
        onTap: () {
          final h = view.habit;
          final full = switch (h.goalType) {
            GoalType.check => 1,
            GoalType.count => h.goalTarget,
            GoalType.timed => h.goalTarget * 60,
          };
          setHabitValue(
            context,
            ref,
            h,
            d,
            done ? 0 : full,
            wasDone: done,
            today: today,
          );
        },
        builder: (_, _) => box,
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              for (var i = 0; i < 7; i++)
                SizedBox(
                  height: cell + 3,
                  width: 30,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: HudText(
                      ['M', 'T', 'W', 'T', 'F', 'S', 'S'][(ws - 1 + i) % 7],
                      style: t.caption,
                    ),
                  ),
                ),
            ],
          ),
          for (var w = 0; w < 12; w++)
            Column(
              children: [
                for (var i = 0; i < 7; i++) dayCell(first.addDays(w * 7 + i)),
              ],
            ),
        ],
      ),
    );
  }
}
