import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/settings.dart';
import '../../data/plan_imports.dart';
import '../../data/providers.dart';
import '../../l10n/strings.dart';
import '../../theme/glow.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_dialog.dart';
import '../../widgets/hud_pickers.dart';

final importedPlansProvider = StreamProvider<List<ImportedPlan>>(
  (ref) => ref.watch(planImportsProvider).watch(),
);

/// Plans that came from a file, each with a way out. Nothing when there are
/// none.
class PlansSection extends ConsumerWidget {
  const PlansSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(importedPlansProvider).value ?? const [];
    if (plans.isEmpty) return const SizedBox.shrink();
    final t = HudType.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Sp.s5),
        HudText(S.plansTitle, style: t.label),
        for (final p in plans) ...[
          const SizedBox(height: Sp.s3),
          HudText(p.name, style: t.body),
          HudText(
            [
              S.planCounts(p.habits, p.tasks, p.done),
              if (p.endDate != null) S.endsOn(p.endDate!.key),
            ].join('  //  '),
            style: t.caption,
          ),
          const SizedBox(height: Sp.s2),
          Wrap(
            spacing: Sp.s3,
            runSpacing: Sp.s3,
            children: [
              if (p.habits > 0)
                HudButton.secondary(
                  label: S.setLastDay,
                  onPressed: () => _pickEnd(context, ref, p),
                ),
              HudButton.danger(
                label: S.removePlan,
                onPressed: () => _remove(context, ref, p),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Future<void> _pickEnd(
    BuildContext context,
    WidgetRef ref,
    ImportedPlan p,
  ) async {
    final today = ref.read(clockProvider).today();
    final d = await showHudDatePicker(
      context,
      initialDate: p.endDate ?? p.lastDay ?? today,
      today: today,
      weekStart: AppSettingsScope.of(context).weekStart,
    );
    if (d == null) return;
    await ref.read(planImportsProvider).setEndDate(p.key, d);
    if (context.mounted) showHudToast(context, S.planEndSet);
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    ImportedPlan p,
  ) async {
    final t = HudType.of(context);
    final overlay = Overlay.of(context).context;
    final plans = ref.read(planImportsProvider);
    final ok = await showHudDialog<bool>(
      context: context,
      title: S.removePlanTitle,
      alarm: true,
      body: HudText(S.removePlanBody(p.name), style: t.body, upper: false),
      actions: [
        Builder(
          builder: (ctx) => HudButton.secondary(
            label: S.cancel,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
        ),
        Builder(
          builder: (ctx) => HudButton.danger(
            label: S.removePlan,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ),
      ],
    );
    if (ok != true) return;
    final undo = await plans.remove(p.key);
    if (overlay.mounted) {
      showHudToast(
        overlay,
        S.planRemoved,
        actionLabel: S.undo,
        onAction: () => plans.restore(undo),
      );
    }
  }
}

/// After importing a plan with a last task but habits that never stop: asks
/// whether they should stop with it.
Future<void> offerPlanEnd(BuildContext context, WidgetRef ref) async {
  final plans = ref.read(planImportsProvider);
  for (final p in await plans.watch().first) {
    final last = p.lastDay;
    if (last == null || p.habits == 0 || p.endDate != null) continue;
    if (!last.isAfter(ref.read(clockProvider).today())) continue;
    if (!context.mounted) return;
    final yes = await showHudDialog<bool>(
      context: context,
      title: S.planEndTitle,
      body: HudText(
        S.planEndBody(last.key),
        style: HudType.of(context).body,
        upper: false,
      ),
      actions: [
        Builder(
          builder: (ctx) => HudButton.secondary(
            label: S.planEndNo,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
        ),
        Builder(
          builder: (ctx) => HudButton(
            label: S.planEndYes(last.key),
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ),
      ],
    );
    if (yes != true) continue;
    await plans.setEndDate(p.key, last);
    if (context.mounted) showHudToast(context, S.planEndSet);
  }
}
