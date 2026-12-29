import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/settings.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/dates.dart';
import '../../domain/repeat_rule.dart';
import '../../l10n/strings.dart';
import '../../theme/chamfer.dart';
import '../../theme/glow.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/habit_glyphs.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_dialog.dart';
import '../../widgets/hud_icons.dart';
import '../../widgets/hud_pickers.dart';
import '../../widgets/interactive.dart';
import '../../widgets/paint_utils.dart';
import 'habit_actions.dart';
import 'habit_row.dart' show MiniStepper;

enum _RepKind { daily, days, weekly, dates, monthly }

class _HabitTemplate {
  const _HabitTemplate(
    this.chip,
    this.name,
    this.icon,
    this.accent,
    this.goal,
    this.target,
  );
  final String chip, name, icon, accent;
  final GoalType goal;
  final int target;
}

const _templates = [
  _HabitTemplate('WATER 8X', 'Drink water', 'water', 'info', GoalType.count, 8),
  _HabitTemplate('DEEP WORK 45M', 'Deep work', 'brain', 'primaryHot', GoalType.timed, 45),
  _HabitTemplate('READ 20M', 'Read', 'book', 'title', GoalType.timed, 20),
  _HabitTemplate('WORKOUT', 'Workout', 'dumbbell', 'live', GoalType.check, 1),
  _HabitTemplate('NO DOOMSCROLL', 'No social scrolling', 'shield', 'primary', GoalType.check, 1),
];

/// Opens the editor: a dialog on desktop, a full-screen page on phone.
Future<void> openHabitEditor(BuildContext context, {Habit? habit}) {
  if (HudTheme.of(context).compact) {
    return Navigator.of(context).push(
      PageRouteBuilder<void>(
        pageBuilder: (ctx, a, b) => HabitEditorPage(habit: habit),
        transitionDuration: const Duration(milliseconds: 240),
        transitionsBuilder: (ctx, a, b, child) => SlideTransition(
          position: Tween(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutExpo)),
          child: child,
        ),
      ),
    );
  }
  return showHudDialog<void>(
    context: context,
    title: habit == null ? S.newHabit.substring(2) : S.editHabit,
    body: HabitEditor(habit: habit),
    actions: const [],
  );
}

/// Phone: the editor as a full page.
class HabitEditorPage extends StatelessWidget {
  const HabitEditorPage({super.key, this.habit});
  final Habit? habit;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    return ColoredBox(
      color: c.chrome,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Sp.s4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TitleCaptionLine(
                habit == null ? S.newHabit.substring(2) : S.editHabit,
              ),
              const SizedBox(height: Sp.s4),
              HabitEditor(habit: habit),
            ],
          ),
        ),
      ),
    );
  }
}

class TitleCaptionLine extends StatelessWidget {
  const TitleCaptionLine(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => HudText(
    text,
    style: HudType.of(context).h2,
    color: HudColors.of(context).title,
    glow: GlowLevel.g2,
  );
}

/// The create/edit form. Fields in spec order (16.3): name, icon, accent,
/// repeat rule, goal type, target, reminder, start date, note.
class HabitEditor extends ConsumerStatefulWidget {
  const HabitEditor({super.key, this.habit});
  final Habit? habit;

  @override
  ConsumerState<HabitEditor> createState() => _HabitEditorState();
}

class _HabitEditorState extends ConsumerState<HabitEditor> {
  late final _name = TextEditingController(text: widget.habit?.name ?? '');
  late final _note = TextEditingController(
    // One part per line, also for plans that join theirs with "  //  ".
    text: (widget.habit?.note ?? '').replaceAll(RegExp(r'\s{2,}//\s{2,}'), '\n'),
  );
  late List<int> _reminders = [...(widget.habit?.reminderMinutes ?? const [])];
  late String _icon = widget.habit?.icon ?? 'check';
  late String _accent = widget.habit?.accent ?? 'primary';
  late GoalType _goal = widget.habit?.goalType ?? GoalType.check;
  late int _target = widget.habit?.goalTarget ?? 1;
  late LocalDate _start;
  late LocalDate? _end = widget.habit?.endDate;
  late _RepKind _kind;
  Set<int> _days = {DateTime.monday, DateTime.wednesday, DateTime.friday};
  Set<int> _dates = {1};
  int _perWeek = 3, _perMonth = 4;
  bool _dirty = false, _tried = false, _saving = false;
  late final String _initialSig;

  @override
  void initState() {
    super.initState();
    _start = widget.habit?.startDate ?? ref.read(clockProvider).today();
    final rule = RepeatRule.decode(widget.habit?.repeat ?? '{}');
    switch (rule) {
      case Daily():
        _kind = _RepKind.daily;
      case Weekdays(:final days):
        _kind = _RepKind.days;
        _days = {...days};
      case WeeklyCount(:final count):
        _kind = _RepKind.weekly;
        _perWeek = count;
      case MonthDays(:final days):
        _kind = _RepKind.dates;
        _dates = {...days};
      case MonthlyCount(:final count):
        _kind = _RepKind.monthly;
        _perMonth = count;
    }
    if (_goal == GoalType.timed && widget.habit == null) _target = 30;
    _initialSig = _sig();
    for (final c in [_name, _note]) {
      c.addListener(_touch);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  RepeatRule get _rule => switch (_kind) {
    _RepKind.daily => const Daily(),
    _RepKind.days => Weekdays(_days),
    _RepKind.weekly => WeeklyCount(_perWeek),
    _RepKind.dates => MonthDays(_dates),
    _RepKind.monthly => MonthlyCount(_perMonth),
  };

  String _sig() => [
    _name.text,
    _note.text,
    _reminders.join(','),
    _icon,
    _accent,
    _goal,
    _target,
    _start,
    _end,
    _kind,
    _days.toList()..sort(),
    _dates.toList()..sort(),
    _perWeek,
    _perMonth,
  ].join('|');

  void _touch() => setState(() => _dirty = _sig() != _initialSig);
  void _upd(VoidCallback f) {
    setState(f);
    _touch();
  }

  String? get _nameError => _name.text.trim().isEmpty ? S.errName : null;
  String? get _rulesError =>
      (_kind == _RepKind.days && _days.isEmpty) ||
          (_kind == _RepKind.dates && _dates.isEmpty)
      ? S.errDays
      : null;
  String? get _endError =>
      _end != null && _end!.isBefore(_start) ? S.errHabitEnd : null;

  Future<void> _save() async {
    setState(() => _tried = true);
    if (_nameError != null || _rulesError != null || _endError != null) {
      return;
    }
    setState(() => _saving = true);
    final base = widget.habit;
    final h = Habit(
      id: base?.id,
      name: _name.text.trim(),
      note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      accent: _accent,
      icon: _icon,
      repeat: _rule.encode(),
      goalType: _goal,
      goalTarget: _goal == GoalType.check ? 1 : _target,
      startDate: _start,
      endDate: _end,
      archived: base?.archived ?? false,
      reminderMinute: _reminders.firstOrNull,
      extraReminders: _reminders.skip(1).toList(),
      sortOrder: base?.sortOrder ?? 0,
    );
    await ref.read(habitRepositoryProvider).saveHabit(h);
    _dirty = false;
    if (!mounted) return;
    showHudToast(context, S.habitSaved);
    Navigator.of(context).pop();
  }

  Future<void> _cancel() async {
    if (_dirty && !await _confirmDiscard()) return;
    _dirty = false;
    if (mounted) Navigator.of(context).pop();
  }

  Future<bool> _confirmDiscard() async {
    final t = HudType.of(context);
    final r = await showHudDialog<bool>(
      context: context,
      title: S.discardTitle,
      body: HudText(S.discardBody, style: t.body),
      actions: [
        Builder(
          builder: (ctx) => HudButton.secondary(
            label: S.keepEditing,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
        ),
        Builder(
          builder: (ctx) => HudButton.danger(
            label: S.discard,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ),
      ],
    );
    return r == true;
  }

  Widget _label(String s) => Padding(
    padding: const EdgeInsets.only(top: Sp.s3, bottom: Sp.s1),
    child: HudText(s, style: HudType.of(context).label),
  );

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final weekStart = AppSettingsScope.of(context).weekStart;
    final wd = [for (var i = 0; i < 7; i++) (weekStart - 1 + i) % 7 + 1];

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard() && context.mounted) {
          setState(() => _dirty = false);
          Navigator.of(context).pop();
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.habit == null) ...[
            HudText(S.templates, style: t.caption),
            const SizedBox(height: Sp.s1),
            Wrap(
              spacing: Sp.s1,
              runSpacing: Sp.s1,
              children: [
                for (final tpl in _templates)
                  HudChip(
                    label: tpl.chip,
                    onTap: () => _upd(() {
                      _name.text = tpl.name;
                      _icon = tpl.icon;
                      _accent = tpl.accent;
                      _goal = tpl.goal;
                      _target = tpl.target;
                      _kind = _RepKind.daily;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: Sp.s3),
          ],
          HudTextField(
            label: S.fieldName,
            controller: _name,
            error: _tried ? _nameError : null,
            hint: S.habitNameHint,
          ),
          _label(S.fieldIcon),
          Wrap(
            spacing: Sp.s1,
            runSpacing: Sp.s1,
            children: [
              for (final g in habitGlyphs.keys)
                _GlyphChoice(
                  name: g,
                  selected: g == _icon,
                  color: accentColor(c, _accent),
                  onTap: () => _upd(() => _icon = g),
                ),
            ],
          ),
          _label(S.fieldAccent),
          Wrap(
            spacing: Sp.s2,
            children: [
              for (final a in habitAccents)
                _AccentChoice(
                  color: accentColor(c, a),
                  name: a,
                  selected: a == _accent,
                  onTap: () => _upd(() => _accent = a),
                ),
            ],
          ),
          _label(S.fieldRepeat),
          Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              child: HudSegmented<_RepKind>(
                options: const {
                  _RepKind.daily: S.repDaily,
                  _RepKind.days: S.repDays,
                  _RepKind.weekly: S.repWeekly,
                  _RepKind.dates: S.repDates,
                  _RepKind.monthly: S.repMonthly,
                },
                selected: _kind,
                onChanged: (k) => _upd(() => _kind = k),
              ),
            ),
          ),
          const SizedBox(height: Sp.s3),
          switch (_kind) {
            _RepKind.daily => const SizedBox.shrink(),
            _RepKind.days => Wrap(
              spacing: Sp.s2,
              runSpacing: Sp.s2,
              children: [
                for (final d in wd)
                  HudChip(
                    label: weekdayNames[d - 1],
                    selected: _days.contains(d),
                    onTap: () => _upd(
                      () => _days.contains(d) ? _days.remove(d) : _days.add(d),
                    ),
                  ),
              ],
            ),
            _RepKind.weekly => _countRow(
              S.timesPerWeek,
              _perWeek,
              7,
              (v) => _upd(() => _perWeek = v),
            ),
            _RepKind.dates => Wrap(
              spacing: Sp.s1,
              runSpacing: Sp.s1,
              children: [
                for (var d = 1; d <= 31; d++)
                  SizedBox(
                    width: 44,
                    child: HudChip(
                      label: '$d',
                      selected: _dates.contains(d),
                      onTap: () => _upd(
                        () => _dates.contains(d)
                            ? _dates.remove(d)
                            : _dates.add(d),
                      ),
                    ),
                  ),
              ],
            ),
            _RepKind.monthly => _countRow(
              S.timesPerMonth,
              _perMonth,
              31,
              (v) => _upd(() => _perMonth = v),
            ),
          },
          if (_tried && _rulesError != null)
            Padding(
              padding: const EdgeInsets.only(top: Sp.s1),
              child: HudText(
                '[!] $_rulesError',
                style: t.caption,
                color: c.alarm,
              ),
            ),
          _label(S.fieldGoal),
          Align(
            alignment: Alignment.centerLeft,
            child: HudSegmented<GoalType>(
              options: const {
                GoalType.check: S.goalCheck,
                GoalType.count: S.goalCount,
                GoalType.timed: S.goalTimed,
              },
              selected: _goal,
              onChanged: (g) => _upd(() {
                if (g == GoalType.timed && _goal != GoalType.timed) {
                  _target = 30;
                }
                if (g == GoalType.count && _goal != GoalType.count) _target = 3;
                _goal = g;
              }),
            ),
          ),
          if (_goal != GoalType.check) ...[
            const SizedBox(height: Sp.s3),
            _goal == GoalType.count
                ? _countRow(
                    S.fieldPerDay,
                    _target,
                    99,
                    (v) => _upd(() => _target = v),
                  )
                : _countRow(
                    S.fieldMinutes,
                    _target,
                    600,
                    (v) => _upd(() => _target = v),
                    step: 5,
                  ),
          ],
          const SizedBox(height: Sp.s4),
          HudReminderPicker(
            label: S.fieldReminder,
            minutes: _reminders,
            onChanged: (m) => _upd(() => _reminders = m),
          ),
          _label(S.fieldStart),
          Row(
            children: [
              _Chevron(
                icon: HudIconData.chevronLeft,
                label: '${S.fieldStart} -1',
                onTap: () => _upd(() => _start = _start.addDays(-1)),
              ),
              const SizedBox(width: Sp.s2),
              HudButton.secondary(
                label: _start.key,
                onPressed: () async {
                  final picked = await showHudDatePicker(
                    context,
                    initialDate: _start,
                    today: ref.read(clockProvider).today(),
                    weekStart: weekStart,
                  );
                  if (picked != null) _upd(() => _start = picked);
                },
              ),
              const SizedBox(width: Sp.s2),
              _Chevron(
                icon: HudIconData.chevronRight,
                label: '${S.fieldStart} +1',
                onTap: () => _upd(() => _start = _start.addDays(1)),
              ),
            ],
          ),
          _label(S.fieldEnd),
          Wrap(
            spacing: Sp.s2,
            runSpacing: Sp.s2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              HudButton.secondary(
                label: _end?.key ?? S.noEnd,
                onPressed: () async {
                  final picked = await showHudDatePicker(
                    context,
                    initialDate: _end ?? _start.addDays(30),
                    today: ref.read(clockProvider).today(),
                    weekStart: weekStart,
                  );
                  if (picked != null) _upd(() => _end = picked);
                },
              ),
              if (_end != null)
                HudChip(
                  label: S.clearEnd,
                  onTap: () => _upd(() => _end = null),
                ),
            ],
          ),
          if (_endError != null)
            Padding(
              padding: const EdgeInsets.only(top: Sp.s1),
              child: HudText('[!] $_endError', style: t.caption, color: c.alarm),
            ),
          const SizedBox(height: Sp.s4),
          HudTextField(label: S.fieldNote, controller: _note, lines: 4),
          const SizedBox(height: Sp.s5),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: Sp.s3,
            runSpacing: Sp.s3,
            children: [
              HudButton.secondary(label: S.cancel, onPressed: _cancel),
              HudButton(label: S.save, onPressed: _saving ? null : _save),
            ],
          ),
        ],
      ),
    );
  }

  Widget _countRow(
    String label,
    int value,
    int max,
    ValueChanged<int> set, {
    int step = 1,
  }) {
    final t = HudType.of(context);
    return Row(
      children: [
        Expanded(child: HudText(label, style: t.caption)),
        MiniStepper(
          value: value,
          target: max,
          step: step,
          label: label,
          format: (v) => v.toString().padLeft(2, '0'),
          onChanged: (v) => set(v.clamp(step, max)),
        ),
      ],
    );
  }
}

class _Chevron extends StatelessWidget {
  const _Chevron({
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
    final size = HudTheme.of(context).compact ? 48.0 : 36.0;
    return Interactive(
      onTap: onTap,
      semanticLabel: label,
      builder: (context, s) => CustomPaint(
        painter: ChamferFramePainter(
          fill: c.bg.withValues(alpha: 0),
          frame: s.hovered ? c.primaryHot : c.primary,
          frameWidth: Stroke.normal,
          cut: Chamfer.s,
          corners: Corners.signature,
        ),
        child: SizedBox.square(
          dimension: size,
          child: Center(
            child: HudIcon(
              icon,
              size: 16,
              color: s.hovered ? c.primaryHot : c.primary,
            ),
          ),
        ),
      ),
    );
  }
}

class _GlyphChoice extends StatelessWidget {
  const _GlyphChoice({
    required this.name,
    required this.selected,
    required this.color,
    required this.onTap,
  });
  final String name;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final size = HudTheme.of(context).compact ? 44.0 : 36.0;
    return Interactive(
      onTap: onTap,
      semanticLabel: name,
      toggled: selected,
      builder: (context, s) => CustomPaint(
        painter: ChamferFramePainter(
          fill: selected
              ? color.withValues(alpha: 0.18)
              : c.bg.withValues(alpha: 0),
          frame: selected
              ? color
              : (s.hovered ? c.primary : c.dim.withValues(alpha: 0.5)),
          frameWidth: selected ? Stroke.heavy : Stroke.hairline,
          cut: Chamfer.s,
          corners: Corners.signature,
        ),
        child: SizedBox.square(
          dimension: size,
          child: Center(
            child: GlyphIcon(
              habitGlyph(name),
              color: selected ? color : c.primary.withValues(alpha: 0.8),
              size: 20,
            ),
          ),
        ),
      ),
    );
  }
}

class _AccentChoice extends StatelessWidget {
  const _AccentChoice({
    required this.color,
    required this.name,
    required this.selected,
    required this.onTap,
  });
  final Color color;
  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final size = HudTheme.of(context).compact ? 44.0 : 36.0;
    return Interactive(
      onTap: onTap,
      semanticLabel: name,
      toggled: selected,
      builder: (context, s) => CustomPaint(
        painter: ChamferFramePainter(
          fill: color,
          frame: selected ? c.title : color,
          frameWidth: selected ? Stroke.heavy : Stroke.hairline,
          cut: Chamfer.s,
          corners: Corners.signature,
          glow: selected
              ? effectiveGlow(context, GlowLevel.g2)
              : GlowLevel.none,
        ),
        child: SizedBox.square(dimension: size),
      ),
    );
  }
}
