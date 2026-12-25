import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../audio/sound_service.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/dates.dart';
import '../../domain/planner_logic.dart';
import '../../effects/motion_widgets.dart';
import '../../effects/shake.dart';
import '../../l10n/strings.dart';
import '../../theme/chamfer.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../theme/glow.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_dialog.dart';
import '../../widgets/hud_icons.dart';
import '../../widgets/interactive.dart';
import '../timer/timer_controller.dart';

/// P1 hot orange, P2 amber, P3 teal (spec 16.4).
Color priorityColor(HudColors c, int p) => switch (p) {
  1 => c.primaryHot,
  3 => c.info,
  _ => c.primary,
};

/// Marks a task done or not, with sound, shake and toast on completion.
Future<void> setTaskDone(
  BuildContext context,
  WidgetRef ref,
  PlannerTask task,
  bool done,
) async {
  final sound = SoundScope.of(context);
  final shake = Shaker.handle(context);
  final overlay = Overlay.of(context).context;
  await ref.read(plannerRepositoryProvider).setDone(task.id!, done);
  if (!done) return;
  sound.play(Sfx.taskComplete);
  shake();
  if (overlay.mounted) showHudToast(overlay, S.taskDone);
}

/// Moves a task to [date] and optionally a time slot.
Future<void> moveTask(
  WidgetRef ref,
  PlannerTask task, {
  LocalDate? date,
  int? start,
  int? end,
  bool clearTime = false,
}) => ref
    .read(plannerRepositoryProvider)
    .saveTask(
      PlannerTask(
        id: task.id,
        title: task.title,
        note: task.note,
        date: date ?? task.date,
        startMinute: clearTime ? null : (start ?? task.startMinute),
        endMinute: clearTime ? null : (end ?? task.endMinute),
        priority: task.priority,
        done: task.done,
        doneAtUtc: task.doneAtUtc,
        subjectId: task.subjectId,
        repeat: task.repeat,
        reminderMinute: task.reminderMinute,
        extraReminders: task.extraReminders,
        sortOrder: task.sortOrder,
      ),
    );

Future<bool> confirmDeleteTask(
  BuildContext context,
  WidgetRef ref,
  PlannerTask task,
) async {
  final t = HudType.of(context);
  final overlay = Overlay.of(context).context;
  final ok = await showHudDialog<bool>(
    context: context,
    title: S.deleteTaskTitle,
    alarm: true,
    body: HudText(S.deleteTaskBody(task.title.toUpperCase()), style: t.body),
    actions: [
      Builder(
        builder: (ctx) => HudButton.secondary(
          label: S.cancel,
          onPressed: () => Navigator.of(ctx).pop(false),
        ),
      ),
      Builder(
        builder: (ctx) => HoldToConfirmButton(
          label: S.delete,
          onConfirmed: () => Navigator.of(ctx).pop(true),
        ),
      ),
    ],
  );
  if (ok != true) return false;
  final repo = ref.read(plannerRepositoryProvider);
  await repo.deleteTask(task.id!);
  if (overlay.mounted) {
    showHudToast(
      overlay,
      S.taskDeleted,
      actionLabel: S.undo,
      onAction: () => repo.restoreTask(task.id!),
    );
  }
  return true;
}

/// A task in a list: priority marker, check box, title, time and priority.
class TaskRow extends ConsumerWidget {
  const TaskRow({
    super.key,
    required this.task,
    this.onOpen,
    this.showDate = false,
    this.dense = false,
  });

  final PlannerTask task;
  final VoidCallback? onOpen;
  final bool showDate;

  /// Week columns: no check box column, smaller text.
  final bool dense;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final compact = HudTheme.of(context).compact;
    final col = priorityColor(c, task.priority);
    final time = task.startMinute == null
        ? ''
        : '${hhmm(task.startMinute!)}${task.endMinute == null ? '' : '-${hhmm(task.endMinute!)}'}';
    final meta = [
      if (showDate && task.date != null) task.date!.key.substring(5),
      if (time.isNotEmpty) time,
      'P${task.priority}',
    ].join('  ');

    return CompletionFlash(
      done: task.done,
      color: c.live,
      child: AnimatedOpacity(
        duration: Motion.fast,
        opacity: task.done ? 0.55 : 1,
        child: Interactive(
          onTap: onOpen,
          semanticLabel: task.title,
          corners: const Corners(),
          builder: (context, s) => Container(
            constraints: BoxConstraints(
              minHeight: dense ? 40 : (compact ? 56 : 48),
            ),
            decoration: BoxDecoration(
              color: s.hovered
                  ? c.primary.withValues(alpha: 0.08)
                  : c.surface.withValues(alpha: 0),
              border: Border(
                bottom: BorderSide(
                  color: c.primary.withValues(alpha: 0.25),
                  width: Stroke.hairline,
                ),
              ),
            ),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(width: 3, color: col),
                  if (!dense)
                    Center(
                      child: HudCheckbox(
                        value: task.done,
                        semanticLabel: task.title,
                        onChanged: (v) => setTaskDone(context, ref, task, v),
                      ),
                    )
                  else
                    if (!dense && !task.done)
                    Center(
                      child: Interactive(
                        onTap: () {
                          SoundScope.of(context).play(Sfx.uiClick);
                          if (task.subjectId != null) {
                            ref
                                .read(timerControllerProvider.notifier)
                                .selectSubject(task.subjectId);
                          }
                          GoRouter.of(context).go('/timer');
                        },
                        semanticLabel: '${S.startFocus} ${task.title}',
                        builder: (context, fs) => SizedBox.square(
                          dimension: compact ? 44 : 34,
                          child: Center(
                            child: HudIcon(
                              HudIconData.timer,
                              size: 16,
                              color: fs.hovered ? c.primaryHot : c.info,
                            ),
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(width: Sp.s2),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: Sp.s1),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          HudText(
                            task.title,
                            style: dense ? t.caption : t.body,
                            color: dense
                                ? (task.done ? c.live : c.primary)
                                : (task.done ? c.live : null),
                            upper: false,
                            maxLines: 2,
                          ),
                          HudText(
                            meta,
                            style: t.caption,
                            color: dense ? col : null,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (!dense && !task.done)
                    Center(
                      child: Interactive(
                        onTap: () {
                          SoundScope.of(context).play(Sfx.uiClick);
                          if (task.subjectId != null) {
                            ref
                                .read(timerControllerProvider.notifier)
                                .selectSubject(task.subjectId);
                          }
                          GoRouter.of(context).go('/timer');
                        },
                        semanticLabel: '${S.startFocus} ${task.title}',
                        builder: (context, fs) => SizedBox.square(
                          dimension: compact ? 44 : 34,
                          child: Center(
                            child: HudIcon(
                              HudIconData.timer,
                              size: 16,
                              color: fs.hovered ? c.primaryHot : c.info,
                            ),
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(width: Sp.s2),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Group heading inside the day list (`CARRIED OVER`, `TODAY`, `DONE`).
class GroupHeader extends StatelessWidget {
  const GroupHeader({
    super.key,
    required this.label,
    required this.count,
    this.alarm = false,
  });
  final String label;
  final int count;
  final bool alarm;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final col = alarm ? c.primaryHot : c.title;
    return Padding(
      padding: const EdgeInsets.only(top: Sp.s3, bottom: Sp.s1),
      child: Row(
        children: [
          HudText(label, style: t.label, color: col, glow: GlowLevel.g1),
          const SizedBox(width: Sp.s2),
          HudText('[${count.toString().padLeft(2, '0')}]', style: t.caption),
          const SizedBox(width: Sp.s2),
          Expanded(
            child: Container(
              height: Stroke.hairline,
              color: col.withValues(alpha: 0.4),
            ),
          ),
        ],
      ),
    );
  }
}
