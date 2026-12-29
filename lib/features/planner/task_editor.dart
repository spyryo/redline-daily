import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/settings.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/dates.dart';
import '../../domain/planner_logic.dart';
import '../../domain/repeat_rule.dart' show weekdayNames;
import '../../l10n/strings.dart';
import '../../theme/chamfer.dart';
import '../../theme/glow.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_dialog.dart';
import '../../widgets/hud_icons.dart';
import '../../widgets/hud_pickers.dart';
import '../../widgets/interactive.dart';
import '../../widgets/paint_utils.dart';
import '../timer/timer_controller.dart';
import 'planner_providers.dart';
import 'task_widgets.dart';

/// Opens the task editor: a dialog on desktop, a full page on phone.
Future<void> openTaskEditor(
  BuildContext context, {
  PlannerTask? task,
  LocalDate? date,
  int? startMinute,
}) {
  final editor = TaskEditor(task: task, date: date, startMinute: startMinute);
  final title = task == null ? S.newTask.substring(2) : S.editTask;
  if (HudTheme.of(context).compact) {
    return Navigator.of(context).push(
      PageRouteBuilder<void>(
        pageBuilder: (ctx, a, b) => ColoredBox(
          color: HudColors.of(ctx).chrome,
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(Sp.s4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HudText(
                    title,
                    style: HudType.of(ctx).h2,
                    color: HudColors.of(ctx).title,
                    glow: GlowLevel.g2,
                  ),
                  const SizedBox(height: Sp.s4),
                  editor,
                ],
              ),
            ),
          ),
        ),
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
    title: title,
    body: editor,
    actions: const [],
  );
}

/// Task fields (spec 16.4): title, date, start/end, priority, subject,
/// reminder, note.
class TaskEditor extends ConsumerStatefulWidget {
  const TaskEditor({super.key, this.task, this.date, this.startMinute});
  final PlannerTask? task;
  final LocalDate? date;
  final int? startMinute;

  @override
  ConsumerState<TaskEditor> createState() => _TaskEditorState();
}

class _TaskEditorState extends ConsumerState<TaskEditor> {
  late final _title = TextEditingController(text: widget.task?.title ?? '');
  late final _note = TextEditingController(
    // One part per line, also for plans that join theirs with "  //  ".
    text: (widget.task?.note ?? '').replaceAll(RegExp(r'\s{2,}//\s{2,}'), '\n'),
  );
  late int? _startMin = widget.task?.startMinute ?? widget.startMinute;
  late int? _endMin =
      widget.task?.endMinute ??
      (widget.startMinute == null
          ? null
          : widget.startMinute! + kDefaultBlockMinutes);
  late List<int> _reminders = [...(widget.task?.reminderMinutes ?? const [])];
  late int _priority = widget.task?.priority ?? 2;
  late String? _subject = widget.task?.subjectId;
  late LocalDate _date;
  bool _tried = false, _dirty = false, _saving = false;
  late final String _initial;

  String _sig() => [
    _title.text,
    _note.text,
    _startMin,
    _endMin,
    _reminders.join(','),
    _priority,
    _subject,
    _date,
  ].join('|');

  @override
  void initState() {
    super.initState();
    _date = widget.task?.date ?? widget.date ?? ref.read(clockProvider).today();
    _initial = _sig();
    for (final c in [_title, _note]) {
      c.addListener(_touch);
    }
  }

  void _touch() => setState(() => _dirty = _sig() != _initial);
  void _upd(VoidCallback f) {
    setState(f);
    _touch();
  }

  @override
  void dispose() {
    for (final c in [_title, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  String? get _titleErr => _title.text.trim().isEmpty ? S.errTitle : null;

  String? get _endErr {
    final e = _endMin;
    if (e == null) return null;
    final s = _startMin;
    if (s == null) return S.errNeedsStart;
    if (e <= s) return S.errEnd;
    return null;
  }

  Future<void> _pickStart() async {
    final res = await showHudTimePicker(
      context,
      initialMinute: _startMin ?? 9 * 60,
      allowClear: _startMin != null,
      title: S.fieldStartTime,
    );
    if (res == null) return;
    _upd(() {
      _startMin = res.minute;
      if (_startMin == null) {
        _endMin = null;
      } else if (_endMin == null || _endMin! <= _startMin!) {
        _endMin = (_startMin! + kDefaultBlockMinutes).clamp(0, 1440);
      }
    });
  }

  Future<void> _pickEnd() async {
    final res = await showHudTimePicker(
      context,
      initialMinute: _endMin ?? ((_startMin ?? 9 * 60) + kDefaultBlockMinutes).clamp(0, 1435),
      allowClear: _endMin != null,
      title: S.fieldEndTime,
    );
    if (res == null) return;
    _upd(() => _endMin = res.minute);
  }

  Future<void> _save() async {
    setState(() => _tried = true);
    if (_titleErr != null || _endErr != null) {
      return;
    }
    setState(() => _saving = true);
    final b = widget.task;
    await ref
        .read(plannerRepositoryProvider)
        .saveTask(
          PlannerTask(
            id: b?.id,
            title: _title.text.trim(),
            note: _note.text.trim().isEmpty ? null : _note.text.trim(),
            date: _date,
            startMinute: _startMin,
            endMinute: _endMin,
            priority: _priority,
            done: b?.done ?? false,
            doneAtUtc: b?.doneAtUtc,
            subjectId: _subject,
            // Moved to another day: wanted again.
            skipped: (b?.skipped ?? false) && _date == b?.date,
            repeat: b?.repeat,
            reminderMinute: _reminders.firstOrNull,
            extraReminders: _reminders.skip(1).toList(),
            sortOrder: b?.sortOrder ?? 0,
          ),
        );
    _dirty = false;
    if (!mounted) return;
    showHudToast(context, S.taskSaved);
    Navigator.of(context).pop();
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

  Future<void> _cancel() async {
    if (_dirty && !await _confirmDiscard()) return;
    _dirty = false;
    if (mounted) Navigator.of(context).pop();
  }

  Widget _label(String s) => Padding(
    padding: const EdgeInsets.only(top: Sp.s4, bottom: Sp.s2),
    child: HudText(s, style: HudType.of(context).label),
  );

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final subjects = ref.watch(subjectsProvider).value ?? const <Subject>[];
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
          HudTextField(
            label: S.fieldTitle,
            controller: _title,
            error: _tried ? _titleErr : null,
          ),
          _label(S.fieldDate),
          Wrap(
            spacing: Sp.s2,
            runSpacing: Sp.s2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Chev(
                icon: HudIconData.chevronLeft,
                label: '${S.fieldDate} -1',
                onTap: () => _upd(() => _date = _date.addDays(-1)),
              ),
              HudButton.secondary(
                label: '${weekdayNames[_date.weekday - 1]} ${_date.key}',
                onPressed: () async {
                  final picked = await showHudDatePicker(
                    context,
                    initialDate: _date,
                    today: ref.read(clockProvider).today(),
                    weekStart: AppSettingsScope.of(context).weekStart,
                  );
                  if (picked != null) _upd(() => _date = picked);
                },
              ),
              _Chev(
                icon: HudIconData.chevronRight,
                label: '${S.fieldDate} +1',
                onTap: () => _upd(() => _date = _date.addDays(1)),
              ),
            ],
          ),
          const SizedBox(height: Sp.s4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    HudText(S.fieldStartTime, style: t.label),
                    const SizedBox(height: Sp.s1),
                    HudButton.secondary(
                      label: _startMin == null ? '--:--' : hhmm(_startMin!),
                      onPressed: _pickStart,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Sp.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    HudText(S.fieldEndTime, style: t.label),
                    const SizedBox(height: Sp.s1),
                    HudButton.secondary(
                      label: _endMin == null ? '--:--' : hhmm(_endMin!),
                      onPressed: _pickEnd,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_endErr != null && (_tried || _endMin != null)) ...[
            const SizedBox(height: Sp.s1),
            HudText('[!] $_endErr', style: t.caption, color: c.alarm),
          ],
          _label(S.fieldPriority),
          Align(
            alignment: Alignment.centerLeft,
            child: HudSegmented<int>(
              options: const {1: 'P1', 2: 'P2', 3: 'P3'},
              selected: _priority,
              onChanged: (v) => _upd(() => _priority = v),
            ),
          ),
          if (subjects.isNotEmpty) ...[
            _label(S.fieldSubject),
            Wrap(
              spacing: Sp.s2,
              runSpacing: Sp.s2,
              children: [
                HudChip(
                  label: S.noSubject,
                  selected: _subject == null,
                  onTap: () => _upd(() => _subject = null),
                ),
                for (final s in subjects)
                  HudChip(
                    label: s.name,
                    selected: _subject == s.id,
                    onTap: () => _upd(() => _subject = s.id),
                  ),
              ],
            ),
          ],
          const SizedBox(height: Sp.s4),
          HudReminderPicker(
            label: S.fieldReminder,
            minutes: _reminders,
            onChanged: (m) => _upd(() => _reminders = m),
          ),
          const SizedBox(height: Sp.s4),
          HudTextField(label: S.fieldNote, controller: _note, lines: 4),
          const SizedBox(height: Sp.s5),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: Sp.s3,
            runSpacing: Sp.s3,
            children: [
              if (widget.task != null)
                HudButton.secondary(
                  label: S.startFocus,
                  onPressed: () {
                    if (_subject != null) {
                      ref
                          .read(timerControllerProvider.notifier)
                          .selectSubject(_subject);
                    }
                    Navigator.of(context).pop();
                    context.go('/timer');
                  },
                ),
              if (widget.task != null && !widget.task!.done)
                HudButton.secondary(
                  label: widget.task!.skipped ? S.unskip : S.skip,
                  onPressed: () {
                    final skip = !widget.task!.skipped;
                    setTasksSkipped(context, ref, [widget.task!], skip);
                    _dirty = false;
                    Navigator.of(context).pop();
                  },
                ),
              if (widget.task != null)
                HudButton.danger(
                  label: S.delete,
                  onPressed: () async {
                    final nav = Navigator.of(context);
                    _dirty = false;
                    if (await confirmDeleteTask(context, ref, widget.task!)) {
                      nav.pop();
                    }
                  },
                ),
              HudButton.secondary(label: S.cancel, onPressed: _cancel),
              HudButton(label: S.save, onPressed: _saving ? null : _save),
            ],
          ),
          // Priority colour preview strip.
          Container(
            margin: const EdgeInsets.only(top: Sp.s3),
            height: 2,
            color: priorityColor(c, _priority),
          ),
        ],
      ),
    );
  }
}

class _Chev extends StatelessWidget {
  const _Chev({required this.icon, required this.label, required this.onTap});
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
