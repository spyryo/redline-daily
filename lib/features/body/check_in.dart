import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../audio/sound_service.dart';
import '../../data/providers.dart';
import '../../domain/dates.dart';
import '../../domain/metrics.dart';
import '../../domain/repeat_rule.dart' show weekdayNames;
import '../../l10n/strings.dart';
import '../../theme/glow.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_dialog.dart';
import '../../widgets/hud_icons.dart';
import '../../widgets/hud_panel.dart';
import '../../widgets/interactive.dart';
import '../habits/habit_providers.dart' show todayProvider;
import '../workout/workout_controller.dart';
import '../workout/workout_page.dart' show showWorkout;
import 'body_providers.dart';

Color readinessColor(HudColors c, Readiness r) => switch (r) {
  Readiness.go => c.live,
  Readiness.half => c.title,
  Readiness.rest => c.alarm,
};

/// One line on the dashboard: what to train today, or a way to say how you
/// slept. While a workout is on it leads back to it.
class CheckInStrip extends ConsumerWidget {
  const CheckInStrip({super.key, required this.today});
  final LocalDate today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final run = ref.watch(workoutProvider);
    final sleep = ref.watch(metricProvider(Metric.sleep))[today];
    final sore = ref.watch(metricProvider(Metric.soreness))[today];
    final r = readiness(sleep: sleep, soreness: sore);
    final (String head, String line, Color col) = run != null
        ? (S.resumeWorkout, run.title, c.live)
        : r == null
        ? (S.checkIn, S.checkInAsk, c.title)
        : (
            r.advice,
            [
              if (sleep != null)
                '${Metric.sleep.label} ${Metric.sleep.withUnit(sleep)}',
              if (sore != null)
                '${Metric.soreness.label} ${Metric.soreness.withUnit(sore)}',
            ].join('  '),
            readinessColor(c, r),
          );
    return HudPanel.flat(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HudText(head, style: t.label, color: col),
                const SizedBox(height: 2),
                HudText(line, style: t.caption, upper: false, maxLines: 1),
              ],
            ),
          ),
          const SizedBox(width: Sp.s3),
          if (run != null)
            HudButton(label: S.resume, onPressed: () => showWorkout(context))
          else
            HudButton.secondary(
              label: r == null ? S.logNumbers : S.edit,
              onPressed: () => openCheckIn(context),
            ),
        ],
      ),
    );
  }
}

/// Asks for the day's numbers. [more] opens with all of them showing.
Future<void> openCheckIn(BuildContext context, {bool more = false}) =>
    showHudDialog<void>(
      context: context,
      title: S.checkIn,
      body: _CheckInForm(more: more),
      actions: const [],
    );

class _CheckInForm extends ConsumerStatefulWidget {
  const _CheckInForm({required this.more});
  final bool more;
  @override
  ConsumerState<_CheckInForm> createState() => _CheckInFormState();
}

class _CheckInFormState extends ConsumerState<_CheckInForm> {
  final _text = {for (final m in Metric.values) m: TextEditingController()};
  late bool _more = widget.more;
  late final LocalDate _today;
  late LocalDate _day;

  /// What was stored for [_day] when the fields were filled.
  Map<Metric, double> _stored = const {};
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _today = ref.read(todayProvider).value ?? ref.read(clockProvider).today();
    _load(_today);
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load(LocalDate day) async {
    _day = day;
    final rows = await ref
        .read(measurementRepositoryProvider)
        .watchRange(day, day)
        .first;
    if (!mounted || _day != day) return;
    setState(() {
      _stored = {
        for (final r in rows)
          if (Metric.byName(r.metric) case final m?) m: r.value,
      };
      for (final m in Metric.values) {
        final v = _stored[m];
        _text[m]!.text = v == null ? '' : m.format(v);
      }
      _ready = true;
    });
  }

  bool _bad(Metric m) =>
      _text[m]!.text.trim().isNotEmpty && m.parse(_text[m]!.text) == null;

  /// Stores what changed. False when a number cannot be right.
  Future<bool> _store() async {
    final wrong = Metric.values.where(_bad);
    if (wrong.isNotEmpty) {
      setState(() => _more = _more || wrong.any((m) => !m.main));
      SoundScope.of(context).play(Sfx.error);
      return false;
    }
    final repo = ref.read(measurementRepositoryProvider);
    for (final m in Metric.values) {
      final text = _text[m]!.text.trim();
      final old = _stored[m];
      if (text == (old == null ? '' : m.format(old))) continue;
      await repo.put(m.name, _day, m.parse(text));
    }
    return true;
  }

  Future<void> _go(int days) async {
    final to = _day.addDays(days);
    if (to.isAfter(_today)) return;
    if (await _store()) await _load(to);
  }

  Future<void> _save() async {
    final overlay = Overlay.of(context, rootOverlay: true).context;
    if (!await _store() || !mounted) return;
    Navigator.of(context).pop();
    if (overlay.mounted) showHudToast(overlay, S.numbersSaved);
  }

  /// The first tap on an empty field brings the last known number, which is
  /// usually close; after that it moves by one step.
  void _nudge(Metric m, int dir) {
    final now = m.parse(_text[m]!.text);
    final v = now == null
        ? ref.read(latestMetricProvider(m))?.value ?? m.typical
        : ((now + dir * m.step) * 10).round() / 10;
    SoundScope.of(context).play(Sfx.countInc);
    setState(() => _text[m]!.text = m.format(v.clamp(m.min, m.max)));
  }

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final r = readiness(
      sleep: Metric.sleep.parse(_text[Metric.sleep]!.text),
      soreness: Metric.soreness.parse(_text[Metric.soreness]!.text),
    );
    Widget arrow(HudIconData icon, String label, VoidCallback? onTap) =>
        Interactive(
          onTap: onTap,
          semanticLabel: label,
          builder: (_, s) => SizedBox.square(
            dimension: 44,
            child: Center(
              child: HudIcon(
                icon,
                size: 16,
                color: onTap == null
                    ? c.dim
                    : (s.hovered ? c.primaryHot : c.primary),
              ),
            ),
          ),
        );
    return IgnorePointer(
      ignoring: !_ready,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              arrow(HudIconData.chevronLeft, '-1', () => _go(-1)),
              SizedBox(
                width: 170,
                child: HudText(
                  _day == _today
                      ? S.planToday
                      : '${weekdayNames[_day.weekday - 1]} ${_day.key}',
                  style: t.label,
                  textAlign: TextAlign.center,
                ),
              ),
              arrow(
                HudIconData.chevronRight,
                '+1',
                _day == _today ? null : () => _go(1),
              ),
            ],
          ),
          for (final m in Metric.values)
            if (_more || m.main)
              _NumberRow(
                metric: m,
                text: _text[m]!,
                bad: _bad(m),
                onChanged: () => setState(() {}),
                onNudge: (d) => _nudge(m, d),
              ),
          if (_more) ...[
            const SizedBox(height: Sp.s2),
            HudText(S.thresholdHint, style: t.caption),
          ],
          if (r != null) ...[
            const SizedBox(height: Sp.s4),
            HudText(
              r.advice,
              style: t.h2,
              color: readinessColor(c, r),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: Sp.s5),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: Sp.s3,
            runSpacing: Sp.s3,
            children: [
              HudButton.secondary(
                label: _more ? S.lessNumbers : S.allNumbers,
                onPressed: () => setState(() => _more = !_more),
              ),
              HudButton.secondary(
                label: S.cancel,
                onPressed: () => Navigator.of(context).pop(),
              ),
              HudButton(label: S.save, onPressed: _save),
            ],
          ),
        ],
      ),
    );
  }
}

class _NumberRow extends StatelessWidget {
  const _NumberRow({
    required this.metric,
    required this.text,
    required this.bad,
    required this.onChanged,
    required this.onNudge,
  });
  final Metric metric;
  final TextEditingController text;
  final bool bad;
  final VoidCallback onChanged;
  final ValueChanged<int> onNudge;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final m = metric;
    Widget button(String sign, int dir) => Interactive(
      onTap: () => onNudge(dir),
      semanticLabel: '${m.label} $sign',
      builder: (_, s) => SizedBox.square(
        dimension: 44,
        child: Center(
          child: HudText(
            sign,
            style: t.h2,
            color: s.hovered || s.pressed ? c.primaryHot : c.primary,
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: Sp.s2),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HudText(m.label, style: t.label),
                HudText(
                  bad
                      ? S.numberRange(m.format(m.min), m.withUnit(m.max))
                      : m.unit.replaceFirst('/', '1-'),
                  style: t.caption,
                  color: bad ? c.alarm : null,
                ),
              ],
            ),
          ),
          button('-', -1),
          SizedBox(
            width: 92,
            child: Semantics(
              label: m.label,
              child: HudTextField(
                label: '',
                number: true,
                maxLength: 6,
                controller: text,
                onChanged: (_) => onChanged(),
              ),
            ),
          ),
          button('+', 1),
        ],
      ),
    );
  }
}
