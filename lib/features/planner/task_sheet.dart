import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models.dart';
import '../../domain/planner_logic.dart' show hhmm;
import '../../domain/repeat_rule.dart' show weekdayNames;
import '../../domain/workout.dart';
import '../../l10n/strings.dart';
import '../../theme/glow.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_dialog.dart';
import '../../widgets/hud_icons.dart';
import '../../widgets/note_lines.dart';
import '../workout/workout_controller.dart';
import '../workout/workout_page.dart';
import 'task_editor.dart';
import 'task_widgets.dart';

/// Opens a task: to read when it has a note, straight to the editor when
/// there is nothing to read.
Future<void> openTask(BuildContext context, PlannerTask task) {
  if (noteLines(task.note).isEmpty) return openTaskEditor(context, task: task);
  return showHudDialog<void>(
    context: context,
    title: task.title,
    body: _TaskSheet(task: task, host: context),
    actions: const [],
  );
}

class _TaskSheet extends ConsumerWidget {
  const _TaskSheet({required this.task, required this.host});
  final PlannerTask task;

  /// The screen underneath, for what opens after this closes.
  final BuildContext host;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final steps = parseWorkout(task.note);
    final going = ref.watch(workoutProvider)?.taskId == task.id;
    final d = task.date;
    void close() => Navigator.of(context).pop();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        HudText(
          [
            if (d != null) '${weekdayNames[d.weekday - 1]} ${d.key}',
            if (task.startMinute case final s?)
              '${hhmm(s)}${task.endMinute == null ? '' : '-${hhmm(task.endMinute!)}'}',
            if (task.done) S.done,
            if (task.skipped) S.groupSkipped,
          ].join('  '),
          style: t.caption,
        ),
        const SizedBox(height: Sp.s4),
        NoteLines(task.note),
        if (steps.isNotEmpty && !task.done) ...[
          const SizedBox(height: Sp.s4),
          WorkoutProfile(steps: steps),
          const SizedBox(height: Sp.s1),
          HudText(
            S.workoutSteps(
              steps.length,
              steps.fold(0, (a, s) => a + s.seconds) ~/ 60,
            ),
            style: t.caption,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: Sp.s3),
          Center(
            child: HudButton(
              label: going ? S.resumeWorkout : S.startWorkout,
              icon: HudIcon(HudIconData.play, color: c.onFill, size: 14),
              onPressed: () {
                close();
                openWorkout(host, ref, task);
              },
            ),
          ),
        ],
        const SizedBox(height: Sp.s5),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: Sp.s3,
          runSpacing: Sp.s3,
          children: [
            HudButton.secondary(
              label: S.edit,
              onPressed: () {
                close();
                openTaskEditor(host, task: task);
              },
            ),
            if (!task.done)
              HudButton.secondary(
                label: task.skipped ? S.unskip : S.skip,
                onPressed: () {
                  setTasksSkipped(host, ref, [task], !task.skipped);
                  close();
                },
              ),
            if (task.done || steps.isNotEmpty)
              HudButton.secondary(
                label: task.done ? S.undoDone : S.done,
                onPressed: () {
                  setTaskDone(host, ref, task, !task.done);
                  close();
                },
              )
            else
              HudButton(
                label: S.done,
                onPressed: () {
                  setTaskDone(host, ref, task, true);
                  close();
                },
              ),
          ],
        ),
      ],
    );
  }
}
