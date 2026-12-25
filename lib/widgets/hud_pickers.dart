import 'package:flutter/widgets.dart';

import '../domain/dates.dart';
import '../domain/planner_logic.dart' show hhmm;
import '../domain/repeat_rule.dart' show weekdayNames;
import '../l10n/strings.dart';
import '../theme/chamfer.dart';
import '../theme/glow.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'hud_button.dart';
import 'hud_controls.dart';
import 'hud_dialog.dart';
import 'hud_icons.dart';
import 'interactive.dart';
import 'paint_utils.dart';

/// Result from [showHudTimePicker]. `null` future means cancelled;
/// `TimePickResult(null)` means explicitly cleared.
class TimePickResult {
  const TimePickResult(this.minute);
  final int? minute;
}

/// Visual time picker dialog with presets and hour/minute steppers.
Future<TimePickResult?> showHudTimePicker(
  BuildContext context, {
  int? initialMinute,
  bool allowClear = false,
  String? title,
}) => showHudDialog<TimePickResult>(
  context: context,
  title: title ?? S.pickTime,
  body: _TimePickerBody(
    initialMinute: initialMinute ?? 9 * 60,
    allowClear: allowClear,
  ),
  actions: const [],
);

class _TimePickerBody extends StatefulWidget {
  const _TimePickerBody({
    required this.initialMinute,
    required this.allowClear,
  });
  final int initialMinute;
  final bool allowClear;

  @override
  State<_TimePickerBody> createState() => _TimePickerBodyState();
}

class _TimePickerBodyState extends State<_TimePickerBody> {
  late int _hour = (widget.initialMinute ~/ 60).clamp(0, 23);
  late int _minute = (widget.initialMinute % 60).clamp(0, 59);

  static const _presets = [
    7 * 60,
    8 * 60 + 30,
    9 * 60,
    12 * 60,
    15 * 60,
    18 * 60,
    20 * 60,
    22 * 60,
  ];

  int get _total => _hour * 60 + _minute;

  void _stepHour(int d) => setState(() => _hour = (_hour + d + 24) % 24);

  void _stepMinute(int d) => setState(() {
    final next = _total + d;
    final wrapped = (next + 1440) % 1440;
    _hour = wrapped ~/ 60;
    _minute = wrapped % 60;
  });

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    String two(int v) => v.toString().padLeft(2, '0');

    Widget unitBox(String label, String val, VoidCallback dec, VoidCallback inc) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          HudText(label, style: t.caption),
          const SizedBox(height: Sp.s1),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _SquareStep(label: '-', onTap: dec),
              const SizedBox(width: Sp.s2),
              SizedBox(
                width: 44,
                child: Center(
                  child: HudText(
                    val,
                    style: t.h1,
                    color: c.live,
                    glow: GlowLevel.g2,
                  ),
                ),
              ),
              const SizedBox(width: Sp.s2),
              _SquareStep(label: '+', onTap: inc),
            ],
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          spacing: Sp.s4,
          runSpacing: Sp.s2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            unitBox('HOUR', two(_hour), () => _stepHour(-1), () => _stepHour(1)),
            unitBox(
              'MIN (5M)',
              two(_minute),
              () => _stepMinute(-5),
              () => _stepMinute(5),
            ),
          ],
        ),
        const SizedBox(height: Sp.s3),
        HudText(S.quickPresets, style: t.caption),
        const SizedBox(height: Sp.s2),
        Wrap(
          spacing: Sp.s2,
          runSpacing: Sp.s2,
          children: [
            for (final m in _presets)
              HudChip(
                label: hhmm(m),
                selected: _total == m,
                onTap: () => setState(() {
                  _hour = m ~/ 60;
                  _minute = m % 60;
                }),
              ),
          ],
        ),
        const SizedBox(height: Sp.s4),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: Sp.s3,
          runSpacing: Sp.s2,
          children: [
            if (widget.allowClear)
              HudButton.secondary(
                label: S.clearTime,
                onPressed: () =>
                    Navigator.of(context).pop(const TimePickResult(null)),
              ),
            HudButton.secondary(
              label: S.cancel,
              onPressed: () => Navigator.of(context).pop(),
            ),
            HudButton(
              label: S.confirm,
              onPressed: () =>
                  Navigator.of(context).pop(TimePickResult(_total)),
            ),
          ],
        ),
      ],
    );
  }
}

class _SquareStep extends StatelessWidget {
  const _SquareStep({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    return Interactive(
      onTap: onTap,
      semanticLabel: label,
      builder: (context, s) => CustomPaint(
        painter: ChamferFramePainter(
          fill: s.pressed ? c.primary.withValues(alpha: 0.2) : c.surface,
          frame: s.hovered ? c.primaryHot : c.primary,
          frameWidth: Stroke.normal,
          cut: Chamfer.s,
          corners: Corners.signature,
        ),
        child: SizedBox.square(
          dimension: 38,
          child: Center(
            child: HudText(
              label,
              style: t.h2,
              color: s.hovered ? c.primaryHot : c.primary,
            ),
          ),
        ),
      ),
    );
  }
}

/// Visual 7-column calendar date picker dialog.
Future<LocalDate?> showHudDatePicker(
  BuildContext context, {
  required LocalDate initialDate,
  LocalDate? today,
  int weekStart = DateTime.monday,
}) => showHudDialog<LocalDate>(
  context: context,
  title: S.pickDate,
  body: _DatePickerBody(
    initialDate: initialDate,
    today: today ?? LocalDate.of(DateTime.now()),
    weekStart: weekStart,
  ),
  actions: const [],
);

class _DatePickerBody extends StatefulWidget {
  const _DatePickerBody({
    required this.initialDate,
    required this.today,
    required this.weekStart,
  });
  final LocalDate initialDate;
  final LocalDate today;
  final int weekStart;

  @override
  State<_DatePickerBody> createState() => _DatePickerBodyState();
}

class _DatePickerBodyState extends State<_DatePickerBody> {
  late LocalDate _month = widget.initialDate.startOfMonth;
  late LocalDate _selected = widget.initialDate;

  static const _months = [
    'JAN',
    'FEB',
    'MAR',
    'APR',
    'MAY',
    'JUN',
    'JUL',
    'AUG',
    'SEP',
    'OCT',
    'NOV',
    'DEC',
  ];

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final first = _month.startOfWeek(widget.weekStart);
    final rows = ((_month.daysInMonth + _month.daysSince(first)) / 7).ceil();
    final prev = _month.addDays(-1).startOfMonth;
    final next = _month.addDays(_month.daysInMonth).startOfMonth;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _NavIcon(
              icon: HudIconData.chevronLeft,
              label: 'PREV',
              onTap: () => setState(() => _month = prev),
            ),
            const SizedBox(width: Sp.s2),
            Expanded(
              child: Center(
                child: HudText(
                  '${_months[_month.month - 1]} ${_month.year}',
                  style: t.h2,
                  color: c.title,
                ),
              ),
            ),
            HudChip(
              label: S.planToday,
              selected: _selected == widget.today,
              onTap: () => setState(() {
                _selected = widget.today;
                _month = widget.today.startOfMonth;
              }),
            ),
            const SizedBox(width: Sp.s2),
            _NavIcon(
              icon: HudIconData.chevronRight,
              label: 'NEXT',
              onTap: () => setState(() => _month = next),
            ),
          ],
        ),
        const SizedBox(height: Sp.s3),
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Center(
                  child: HudText(
                    weekdayNames[(widget.weekStart - 1 + i) % 7].substring(
                      0,
                      2,
                    ),
                    style: t.caption,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: Sp.s1),
        for (var r = 0; r < rows; r++)
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: _dayCell(context, first.addDays(r * 7 + i)),
                ),
            ],
          ),
        const SizedBox(height: Sp.s4),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: Sp.s3,
          children: [
            HudButton.secondary(
              label: S.cancel,
              onPressed: () => Navigator.of(context).pop(),
            ),
            HudButton(
              label: S.confirm,
              onPressed: () => Navigator.of(context).pop(_selected),
            ),
          ],
        ),
      ],
    );
  }

  Widget _dayCell(BuildContext context, LocalDate d) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    if (d.month != _month.month) return const SizedBox(height: 38);
    final sel = d == _selected;
    final isToday = d == widget.today;
    return Interactive(
      onTap: () => setState(() => _selected = d),
      semanticLabel: d.key,
      toggled: sel,
      corners: Corners.topLeftOnly,
      builder: (context, s) => Container(
        height: 38,
        margin: const EdgeInsets.all(2),
        child: CustomPaint(
          painter: ChamferFramePainter(
            fill: sel
                ? c.primaryHot
                : (s.hovered ? c.primary.withValues(alpha: 0.15) : c.surface),
            frame: sel ? c.primaryHot : (isToday ? c.live : c.dim),
            frameWidth: sel || isToday ? Stroke.normal : Stroke.hairline,
            cut: 4,
            corners: Corners.topLeftOnly,
          ),
          child: Center(
            child: HudText(
              '${d.day}',
              style: t.caption,
              color: sel ? c.onFill : (isToday ? c.live : c.primary),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavIcon extends StatelessWidget {
  const _NavIcon({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final HudIconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    return Interactive(
      onTap: onTap,
      semanticLabel: label,
      builder: (context, s) => SizedBox.square(
        dimension: 36,
        child: Center(
          child: HudIcon(
            icon,
            size: 16,
            color: s.hovered ? c.primaryHot : c.primary,
          ),
        ),
      ),
    );
  }
}

/// Interactive chip list for picking zero or more reminder times visually.
class HudReminderPicker extends StatelessWidget {
  const HudReminderPicker({
    super.key,
    required this.label,
    required this.minutes,
    required this.onChanged,
  });

  final String label;
  final List<int> minutes;
  final ValueChanged<List<int>> onChanged;

  Future<void> _add(BuildContext context) async {
    final res = await showHudTimePicker(
      context,
      initialMinute: minutes.isEmpty ? 9 * 60 : minutes.last,
    );
    if (res?.minute == null) return;
    final next = {...minutes, res!.minute!}.toList()..sort();
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final t = HudType.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        HudText(label, style: t.label),
        const SizedBox(height: Sp.s2),
        Wrap(
          spacing: Sp.s2,
          runSpacing: Sp.s2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final m in minutes)
              HudChip(
                label: '${hhmm(m)}  X',
                selected: true,
                onTap: () => onChanged(minutes.where((x) => x != m).toList()),
              ),
            HudButton.secondary(
              label: S.addReminder,
              onPressed: () => _add(context),
            ),
          ],
        ),
      ],
    );
  }
}
