import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/strings.dart';
import '../../theme/glow.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_dialog.dart';
import '../planner/planner_providers.dart' show subjectsProvider;
import '../stats/stats_providers.dart' show yearSessionsProvider;
import 'timer_controller.dart';

/// Labels, most recently used first.
final recentLabelsProvider = Provider<List<String>>((ref) {
  final subjects = ref.watch(subjectsProvider).value ?? const [];
  final sessions = ref.watch(yearSessionsProvider).value ?? const [];
  final last = <String, int>{};
  for (final s in sessions) {
    final at = last[s.subjectId];
    if (at == null || s.startUtc > at) last[s.subjectId] = s.startUtc;
  }
  final list = subjects.where((s) => !s.archived).toList()
    ..sort((a, b) => (last[b.id] ?? 0).compareTo(last[a.id] ?? 0));
  return [for (final s in list) s.name];
});

/// What every START button calls. Pausing, resuming and breaks go straight
/// through; a new focus session asks what it is for first.
Future<void> startFocusFlow(BuildContext context, WidgetRef ref) async {
  final ctl = ref.read(timerControllerProvider.notifier);
  if (!ctl.needsLabel) {
    ctl.toggle();
    return;
  }
  final label = await showHudDialog<String>(
    context: context,
    title: S.labelTitle,
    body: const _LabelForm(),
    actions: const [],
  );
  if (label != null) await ctl.startWithLabel(label);
}

class _LabelForm extends ConsumerStatefulWidget {
  const _LabelForm();
  @override
  ConsumerState<_LabelForm> createState() => _LabelFormState();
}

class _LabelFormState extends ConsumerState<_LabelForm> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  bool _missing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _start(String label) {
    if (label.trim().isEmpty) {
      setState(() => _missing = true);
      return;
    }
    Navigator.of(context).pop(label);
  }

  @override
  Widget build(BuildContext context) {
    final t = HudType.of(context);
    final recent = ref.watch(recentLabelsProvider).take(6).toList();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HudTextField(
          label: S.labelField,
          hint: S.labelHint,
          controller: _text,
          focusNode: _focus,
          maxLength: 40,
          error: _missing && _text.text.trim().isEmpty ? S.labelNeeded : null,
          onSubmitted: _start,
        ),
        if (recent.isNotEmpty) ...[
          const SizedBox(height: Sp.s4),
          HudText(S.labelRecent, style: t.caption),
          const SizedBox(height: Sp.s2),
          Wrap(
            spacing: Sp.s2,
            runSpacing: Sp.s2,
            children: [
              for (final name in recent)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 220),
                  child: HudChip(label: name, onTap: () => _start(name)),
                ),
            ],
          ),
        ],
        const SizedBox(height: Sp.s5),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: Sp.s3,
          runSpacing: Sp.s2,
          children: [
            HudButton.secondary(
              label: S.cancel,
              onPressed: () => Navigator.of(context).pop(),
            ),
            HudButton(
              label: S.startFocusLong,
              onPressed: () => _start(_text.text),
            ),
          ],
        ),
      ],
    );
  }
}
