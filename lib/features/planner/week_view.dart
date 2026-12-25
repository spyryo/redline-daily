import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../audio/sound_service.dart';
import '../../data/models.dart';
import '../../domain/dates.dart';
import '../../domain/planner_logic.dart';
import '../../domain/repeat_rule.dart' show weekdayNames;
import '../../effects/motion_widgets.dart';
import '../../l10n/strings.dart';
import '../../theme/chamfer.dart';
import '../../theme/glow.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_dialog.dart';
import '../../widgets/interactive.dart';
import '../../widgets/paint_utils.dart';
import 'task_editor.dart';
import 'task_widgets.dart';

/// Week overview (spec 16.4): seven columns with each day's tasks and a
/// completion bar. Desktop: drag a task to another column. Phone: a list
/// per day; long-press a task to pick its new day.
class WeekView extends ConsumerWidget {
  const WeekView({
    super.key,
    required this.weekStart,
    required this.tasks,
    required this.today,
    required this.onOpenDay,
  });

  final LocalDate weekStart;
  final List<PlannerTask> tasks;
  final LocalDate today;
  final ValueChanged<LocalDate> onOpenDay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final compact = HudTheme.of(context).compact;
    final days = [for (var i = 0; i < 7; i++) weekStart.addDays(i)];
    List<PlannerTask> of(LocalDate d) =>
        tasks.where((t) => t.date == d).toList()..sort((a, b) {
          if (a.done != b.done) return a.done ? 1 : -1;
          final sa = a.startMinute ?? 99999, sb = b.startMinute ?? 99999;
          return sa != sb ? sa - sb : a.priority - b.priority;
        });

    if (compact) {
      return ListView(
        key: const PageStorageKey('plan-week'),
        padding: EdgeInsets.only(bottom: bottomInset(context) + 64),
        children: [
          for (final (i, d) in days.indexed)
            StaggerIn(
              index: i,
              child: _DayColumn(
                day: d,
                tasks: of(d),
                today: today,
                onOpenDay: onOpenDay,
                compact: true,
              ),
            ),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, d) in days.indexed) ...[
          if (i > 0) const SizedBox(width: Sp.s2),
          Expanded(
            child: StaggerIn(
              index: i,
              child: _DayColumn(
                day: d,
                tasks: of(d),
                today: today,
                onOpenDay: onOpenDay,
                compact: false,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _DayColumn extends ConsumerWidget {
  const _DayColumn({
    required this.day,
    required this.tasks,
    required this.today,
    required this.onOpenDay,
    required this.compact,
  });
  final LocalDate day, today;
  final List<PlannerTask> tasks;
  final ValueChanged<LocalDate> onOpenDay;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final isToday = day == today;
    final completion = dayCompletion(tasks);

    final Widget header = Interactive(
      onTap: () => onOpenDay(day),
      semanticLabel: day.key,
      corners: Corners.topLeftOnly,
      builder: (context, s) => Padding(
        padding: const EdgeInsets.fromLTRB(Sp.s2, Sp.s2, Sp.s2, Sp.s1),
        // Two short lines so narrow columns never overflow.
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HudText(
              weekdayNames[day.weekday - 1],
              style: t.label,
              color: isToday ? c.live : (s.hovered ? c.primaryHot : c.title),
              glow: isToday ? GlowLevel.g2 : GlowLevel.g1,
              maxLines: 1,
            ),
            Wrap(
              spacing: Sp.s2,
              children: [
                HudText(day.key.substring(5), style: t.caption),
                HudText(
                  '${tasks.where((x) => x.done).length}/${tasks.length}',
                  style: t.caption,
                ),
              ],
            ),
          ],
        ),
      ),
    );

    return DragTarget<PlannerTask>(
      onWillAcceptWithDetails: (d) => d.data.date != day,
      onAcceptWithDetails: (d) {
        SoundScope.of(context).play(Sfx.uiClick);
        moveTask(ref, d.data, date: day);
      },
      builder: (context, cand, _) {
        final hot = cand.isNotEmpty;
        return CustomPaint(
          painter: ChamferFramePainter(
            fill: hot ? c.primaryHot.withValues(alpha: 0.08) : c.surface,
            frame: hot
                ? c.primaryHot
                : (isToday ? c.live : c.primary.withValues(alpha: 0.55)),
            frameWidth: hot || isToday ? Stroke.heavy : Stroke.normal,
            cut: Chamfer.m,
            corners: Corners.signature,
            dots: c.primary.withValues(alpha: c.isDark ? 0.06 : 0.05),
          ),
          child: Column(
            mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Sp.s2),
                child: SegmentedBar(value: completion ?? 0, segments: 7),
              ),
              const SizedBox(height: Sp.s1),
              if (tasks.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(Sp.s2),
                  child: HudText('--', style: t.caption),
                ),
              if (compact)
                for (final x in tasks) _PhoneTask(task: x)
              else
                Expanded(
                  child: ListView(
                    children: [for (final x in tasks) _DesktopTask(task: x)],
                  ),
                ),
              const SizedBox(height: Sp.s2),
            ],
          ),
        );
      },
    );
  }
}

class _DesktopTask extends StatelessWidget {
  const _DesktopTask({required this.task});
  final PlannerTask task;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final row = TaskRow(
      task: task,
      dense: true,
      onOpen: () => openTaskEditor(context, task: task),
    );
    return Draggable<PlannerTask>(
      data: task,
      feedback: HudTheme(
        colors: c,
        compact: false,
        child: DefaultTextStyle(
          style: DefaultTextStyle.of(context).style,
          child: SizedBox(
            width: 160,
            child: ColoredBox(color: c.surface, child: row),
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.3, child: row),
      child: row,
    );
  }
}

class _PhoneTask extends ConsumerWidget {
  const _PhoneTask({required this.task});
  final PlannerTask task;

  @override
  Widget build(BuildContext context, WidgetRef ref) => GestureDetector(
    onLongPress: () => _pickDay(context, ref),
    child: TaskRow(
      task: task,
      onOpen: () => openTaskEditor(context, task: task),
    ),
  );

  Future<void> _pickDay(BuildContext context, WidgetRef ref) async {
    final from = task.date!.addDays(-3);
    await showHudDialog<void>(
      context: context,
      title: S.moveToDay,
      body: Builder(
        builder: (ctx) => Wrap(
          spacing: Sp.s2,
          runSpacing: Sp.s2,
          children: [
            for (var i = 0; i < 10; i++)
              HudChip(
                label:
                    '${weekdayNames[from.addDays(i).weekday - 1]} ${from.addDays(i).key.substring(5)}',
                selected: from.addDays(i) == task.date,
                onTap: () {
                  moveTask(ref, task, date: from.addDays(i));
                  Navigator.of(ctx).pop();
                  showHudToast(context, S.taskMoved);
                },
              ),
          ],
        ),
      ),
      actions: [
        Builder(
          builder: (ctx) => HudButton.secondary(
            label: S.cancel,
            onPressed: () => Navigator.of(ctx).pop(),
          ),
        ),
      ],
    );
  }
}
