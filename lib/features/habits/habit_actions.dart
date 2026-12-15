import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../audio/sound_service.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/dates.dart';
import '../../domain/habit_logic.dart';
import '../../effects/shake.dart';
import '../../l10n/strings.dart';
import '../../theme/tokens.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_dialog.dart';
import '../../theme/glow.dart';
import '../../theme/typography.dart';

/// Accent tokens a habit may use. Red is reserved for alarms (spec 2.2).
const habitAccents = ['primary', 'primaryHot', 'title', 'live', 'info'];

Color accentColor(HudColors c, String name) => switch (name) {
  'primaryHot' => c.primaryHot,
  'title' => c.title,
  'live' => c.live,
  'info' => c.info,
  _ => c.primary,
};

/// Writes a habit value for [date] and fires the completion effects
/// (sound, shake, toast) when it crosses into "done" for today.
Future<void> setHabitValue(
  BuildContext context,
  WidgetRef ref,
  Habit habit,
  LocalDate date,
  int value, {
  required bool wasDone,
  required LocalDate today,
}) async {
  final repo = ref.read(habitRepositoryProvider);
  final done = goalMet(habit.goalType, habit.goalTarget, value);
  // Resolve everything from the row's context before awaiting: the row may
  // be rebuilt or moved (completed habits sink) by the time the write ends.
  final sound = SoundScope.of(context);
  final overlayContext = Overlay.of(context).context;
  final shake = Shaker.handle(context);
  if (value <= 0) {
    await repo.clearEntry(habit.id!, date);
  } else {
    await repo.setEntry(habit.id!, date, value: value, completed: done);
  }
  if (!overlayContext.mounted) return;
  if (done && !wasDone) {
    sound.play(Sfx.habitComplete);
    if (date == today) {
      shake();
      showHudToast(overlayContext, S.habitLoggedToast);
    }
  }
}

/// Delete with confirmation, then an UNDO toast (spec 15.6).
Future<bool> confirmDeleteHabit(
  BuildContext context,
  WidgetRef ref,
  Habit habit,
) async {
  final t = HudType.of(context);
  final ok = await showHudDialog<bool>(
    context: context,
    title: S.deleteTitle,
    alarm: true,
    body: HudText(S.deleteBody(habit.name.toUpperCase()), style: t.body),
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
  if (ok != true || !context.mounted) return false;
  final repo = ref.read(habitRepositoryProvider);
  await repo.deleteHabit(habit.id!);
  if (context.mounted) {
    showHudToast(
      context,
      S.habitDeleted,
      actionLabel: S.undo,
      onAction: () => repo.restoreHabit(habit.id!),
    );
  }
  return true;
}

/// Small `FLAME 12` streak badge.
class StreakBadge extends StatelessWidget {
  const StreakBadge({super.key, required this.count, required this.unit});
  final int count;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final hot = count > 0;
    return HudText(
      '${S.flame} $count${unit == 'D' ? '' : unit}',
      style: t.caption,
      color: hot ? c.primaryHot : c.dim,
      glow: hot ? GlowLevel.g1 : GlowLevel.none,
    );
  }
}
