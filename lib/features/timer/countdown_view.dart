import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/dates.dart';
import '../../domain/planner_logic.dart' show hhmm;
import '../../domain/repeat_rule.dart' show weekdayNames;
import '../../domain/timer_engine.dart';
import '../../effects/motion_widgets.dart';
import '../../l10n/strings.dart';
import '../../theme/chamfer.dart';
import '../../theme/glow.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_states.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_dialog.dart';
import '../../widgets/hud_pickers.dart';
import '../../widgets/interactive.dart';
import '../../widgets/paint_utils.dart';

final targetsProvider = StreamProvider<List<ExamTarget>>(
  (ref) => ref.watch(studyRepositoryProvider).watchTargets(),
);

Color statusColor(HudColors c, CountdownStatus s) => switch (s) {
  CountdownStatus.calm => c.live,
  CountdownStatus.warning => c.title,
  CountdownStatus.critical => c.alarm,
  CountdownStatus.done => c.dim,
};

String statusText(CountdownStatus s) => switch (s) {
  CountdownStatus.calm => S.statusCalm,
  CountdownStatus.warning => S.statusWarning,
  CountdownStatus.critical => S.statusCritical,
  CountdownStatus.done => S.targetDone,
};

/// Countdown mode (spec 6.4 / 16.6): one panel per exam or deadline with
/// big D:H:M:S digits and a status lamp.
class CountdownView extends ConsumerStatefulWidget {
  const CountdownView({super.key});
  @override
  ConsumerState<CountdownView> createState() => _CountdownViewState();
}

class _CountdownViewState extends ConsumerState<CountdownView> {
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = HudType.of(context);
    final c = HudColors.of(context);
    final now = ref.watch(clockProvider).nowUtcMs();
    final targets = ref.watch(targetsProvider).value ?? const <ExamTarget>[];
    final upcoming = targets.where((x) => x.targetUtc > now).toList();
    final past = targets
        .where((x) => x.targetUtc <= now)
        .toList()
        .reversed
        .toList();

    return ListView(
      key: const PageStorageKey('countdown'),
      padding: EdgeInsets.only(bottom: bottomInset(context)),
      children: [
        Row(
          children: [
            Expanded(
              child: HudText(
                S.targetsTitle,
                style: t.h2,
                color: c.title,
                glow: GlowLevel.g2,
              ),
            ),
            HudButton(
              label: S.newTarget,
              onPressed: () => openTargetEditor(context),
            ),
          ],
        ),
        const SizedBox(height: Sp.s3),
        if (targets.isEmpty)
          HudEmptyState(
            text: S.noTargets,
            hint: S.noTargetsHint,
            model: 'hourglass',
            compact: true,
            action: HudButton(
              label: S.newTarget,
              onPressed: () => openTargetEditor(context),
            ),
          ),
        for (final (i, x) in [...upcoming, ...past].indexed)
          StaggerIn(
            key: ValueKey(x.id),
            index: i,
            child: Padding(
              padding: const EdgeInsets.only(bottom: Sp.s3),
              child: _TargetCard(target: x, now: now),
            ),
          ),
      ],
    );
  }
}

class _TargetCard extends StatelessWidget {
  const _TargetCard({required this.target, required this.now});
  final ExamTarget target;
  final int now;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final compact = HudTheme.of(context).compact;
    final st = countdownStatus(target.targetUtc, now);
    final col = statusColor(c, st);
    final (d, h, m, s) = dhms(target.targetUtc, now);
    final local = DateTime.fromMillisecondsSinceEpoch(
      target.targetUtc,
      isUtc: true,
    ).toLocal();
    final date = LocalDate.of(local);
    String two(int v) => v.toString().padLeft(2, '0');

    Widget unit(String v, String u) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Glow(
          level: st == CountdownStatus.done ? GlowLevel.none : GlowLevel.g2,
          child: Text(
            v,
            style: t.numberBig.style.copyWith(
              color: col,
              fontSize: compact ? 30 : 40,
            ),
          ),
        ),
        HudText(u, style: t.caption),
      ],
    );

    return Interactive(
      onTap: () => openTargetEditor(context, target: target),
      semanticLabel: target.name,
      corners: Corners.signature,
      cut: Chamfer.m,
      builder: (context, st2) => CustomPaint(
        painter: ChamferFramePainter(
          fill: c.surface,
          frame: st2.hovered ? c.primaryHot : col.withValues(alpha: 0.8),
          frameWidth: st == CountdownStatus.critical
              ? Stroke.heavy
              : Stroke.normal,
          cut: Chamfer.m,
          corners: Corners.signature,
          dots: c.primary.withValues(alpha: c.isDark ? 0.06 : 0.05),
        ),
        child: Padding(
          padding: EdgeInsets.all(compact ? Sp.s4 : Sp.s5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  StatusLamp(color: col),
                  const SizedBox(width: Sp.s2),
                  Expanded(
                    child: HudText(
                      target.name,
                      style: t.h2,
                      color: c.title,
                      maxLines: 2,
                    ),
                  ),
                  HudText(statusText(st), style: t.caption, color: col),
                ],
              ),
              HudText(
                '${weekdayNames[date.weekday - 1]} ${date.key}  ${hhmm(local.hour * 60 + local.minute)}',
                style: t.caption,
              ),
              const SizedBox(height: Sp.s3),
              Wrap(
                spacing: Sp.s4,
                runSpacing: Sp.s2,
                children: [
                  unit(d.toString().padLeft(2, '0'), 'DAYS'),
                  unit(two(h), 'HRS'),
                  unit(two(m), 'MIN'),
                  unit(two(s), 'SEC'),
                ],
              ),
              if (target.note != null) ...[
                const SizedBox(height: Sp.s2),
                HudText(target.note!, style: t.body, upper: false),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> openTargetEditor(BuildContext context, {ExamTarget? target}) =>
    showHudDialog<void>(
      context: context,
      title: target == null ? S.newTarget.substring(2) : S.editTarget,
      body: _TargetForm(target: target),
      actions: const [],
    );

class _TargetForm extends ConsumerStatefulWidget {
  const _TargetForm({this.target});
  final ExamTarget? target;
  @override
  ConsumerState<_TargetForm> createState() => _TargetFormState();
}

class _TargetFormState extends ConsumerState<_TargetForm> {
  late final _name = TextEditingController(text: widget.target?.name ?? '');
  late final _note = TextEditingController(text: widget.target?.note ?? '');
  late int _minute;
  late LocalDate _date;
  bool _tried = false;

  @override
  void initState() {
    super.initState();
    final t = widget.target;
    if (t != null) {
      final l = DateTime.fromMillisecondsSinceEpoch(
        t.targetUtc,
        isUtc: true,
      ).toLocal();
      _date = LocalDate.of(l);
      _minute = l.hour * 60 + l.minute;
    } else {
      _date = ref.read(clockProvider).today().addDays(7);
      _minute = 9 * 60;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _tried = true);
    final min = _minute;
    if (_name.text.trim().isEmpty) return;
    final local = DateTime(
      _date.year,
      _date.month,
      _date.day,
      min ~/ 60,
      min % 60,
    );
    await ref
        .read(studyRepositoryProvider)
        .saveTarget(
          ExamTarget(
            id: widget.target?.id,
            name: _name.text.trim(),
            targetUtc: local.toUtc().millisecondsSinceEpoch,
            note: _note.text.trim().isEmpty ? null : _note.text.trim(),
          ),
        );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = HudType.of(context);
    Widget shift(String label, int days) => HudButton.secondary(
      label: label,
      onPressed: () => setState(() => _date = _date.addDays(days)),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HudTextField(
          label: S.targetName,
          controller: _name,
          hint: S.targetNameHint,
          error: _tried && _name.text.trim().isEmpty ? S.errName : null,
        ),
        const SizedBox(height: Sp.s4),
        HudText(S.fieldDate, style: t.label),
        const SizedBox(height: Sp.s2),
        Wrap(
          spacing: Sp.s2,
          runSpacing: Sp.s2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            HudButton.secondary(
              label: '${weekdayNames[_date.weekday - 1]} ${_date.key}',
              onPressed: () async {
                final picked = await showHudDatePicker(
                  context,
                  initialDate: _date,
                  today: ref.read(clockProvider).today(),
                );
                if (picked != null) setState(() => _date = picked);
              },
            ),
            shift('-7D', -7),
            shift('+7D', 7),
          ],
        ),
        const SizedBox(height: Sp.s4),
        HudText(S.targetTime, style: t.label),
        const SizedBox(height: Sp.s2),
        Align(
          alignment: Alignment.centerLeft,
          child: HudButton.secondary(
            label: hhmm(_minute),
            onPressed: () async {
              final res = await showHudTimePicker(
                context,
                initialMinute: _minute,
              );
              if (res?.minute != null) setState(() => _minute = res!.minute!);
            },
          ),
        ),
        const SizedBox(height: Sp.s4),
        HudTextField(label: S.fieldNote, controller: _note),
        const SizedBox(height: Sp.s5),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: Sp.s3,
          runSpacing: Sp.s3,
          children: [
            if (widget.target != null)
              HoldToConfirmButton(
                label: S.deleteTarget,
                onConfirmed: () async {
                  final nav = Navigator.of(context);
                  await ref
                      .read(studyRepositoryProvider)
                      .deleteTarget(widget.target!.id!);
                  nav.pop();
                },
              ),
            HudButton.secondary(
              label: S.cancel,
              onPressed: () => Navigator.of(context).pop(),
            ),
            HudButton(label: S.save, onPressed: _save),
          ],
        ),
      ],
    );
  }
}
