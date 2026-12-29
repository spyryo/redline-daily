import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../audio/sound_service.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/dates.dart';
import '../../domain/planner_logic.dart';
import '../../domain/repeat_rule.dart' show weekdayNames;
import '../../effects/motion_widgets.dart';
import '../../l10n/strings.dart';
import '../../theme/chamfer.dart';
import '../../theme/glow.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_states.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_icons.dart';
import '../../widgets/hud_panel.dart';
import '../../widgets/interactive.dart';
import '../../widgets/paint_utils.dart';
import '../habits/habit_providers.dart' show todayProvider, weekStartProvider;
import 'day_grid.dart';
import 'planner_providers.dart';
import 'task_editor.dart';
import 'task_sheet.dart';
import 'task_widgets.dart';
import 'week_view.dart';

enum PlanView { day, week }

enum DayMode { grid, list }

/// 03 PLAN (spec 16.4): `{<} {TODAY} {>}`, DAY | WEEK, GRID | LIST, and a
/// quick-add bar. `N` opens a new task.
class PlannerScreen extends ConsumerStatefulWidget {
  const PlannerScreen({super.key});

  @override
  ConsumerState<PlannerScreen> createState() => _PlannerScreenState();
}

class _PlannerScreenState extends ConsumerState<PlannerScreen> {
  LocalDate? _day;
  PlanView _view = PlanView.day;
  DayMode _mode = DayMode.list;
  final _quick = TextEditingController();

  @override
  void dispose() {
    _quick.dispose();
    super.dispose();
  }

  bool _textFocused() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    return ctx != null &&
        ctx.findAncestorStateOfType<EditableTextState>() != null;
  }

  Future<void> _quickAdd(LocalDate day) async {
    final title = _quick.text.trim();
    if (title.isEmpty) return;
    SoundScope.of(context).play(Sfx.uiClick);
    _quick.clear();
    await ref
        .read(plannerRepositoryProvider)
        .saveTask(PlannerTask(title: title, date: day));
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider).value;
    if (today == null) return const Center(child: HudLoading(text: S.loading));
    final day = _day ?? today;
    final ws = ref.watch(weekStartProvider);
    final compact = HudTheme.of(context).compact;
    final pad = compact ? Sp.s3 : Sp.s5;
    final step = _view == PlanView.week ? 7 : 1;
    final t = HudType.of(context);
    final c = HudColors.of(context);

    final week0 = day.startOfWeek(ws);
    final range = _view == PlanView.week
        ? (week0, week0.addDays(6))
        : (day, day);
    final tasks = ref.watch(tasksInRangeProvider(range));
    final carried = ref.watch(carriedOverProvider(today));

    final caption = _view == PlanView.week
        ? '${week0.key.substring(5)} .. ${week0.addDays(6).key.substring(5)}'
        : '${weekdayNames[day.weekday - 1]} ${day.key}';

    final header = Wrap(
      spacing: Sp.s3,
      runSpacing: Sp.s2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _NavBtn(
              icon: HudIconData.chevronLeft,
              label: 'PREV',
              onTap: () => setState(() => _day = day.addDays(-step)),
            ),
            const SizedBox(width: Sp.s1),
            HudButton.secondary(
              label: S.planToday,
              onPressed: day == today
                  ? null
                  : () => setState(() => _day = today),
            ),
            const SizedBox(width: Sp.s1),
            _NavBtn(
              icon: HudIconData.chevronRight,
              label: 'NEXT',
              onTap: () => setState(() => _day = day.addDays(step)),
            ),
          ],
        ),
        HudText(
          caption,
          style: t.h2,
          color: day == today ? c.live : c.title,
          glow: GlowLevel.g2,
        ),
        HudSegmented<PlanView>(
          options: const {PlanView.day: S.viewDay, PlanView.week: S.viewWeek},
          selected: _view,
          onChanged: (v) => setState(() => _view = v),
        ),
        if (_view == PlanView.day)
          HudSegmented<DayMode>(
            options: const {DayMode.list: S.viewList, DayMode.grid: S.viewGrid},
            selected: _mode,
            onChanged: (v) => setState(() => _mode = v),
          ),
        if (!compact)
          HudButton(
            label: S.newTask,
            onPressed: () => openTaskEditor(context, date: day),
          ),
      ],
    );

    final quickAdd = HudTextField(
      label: S.quickAddLabel,
      controller: _quick,
      hint: S.quickAddHint,
      onSubmitted: (_) => _quickAdd(day),
    );

    final list = tasks.value ?? const <PlannerTask>[];
    final Widget body = switch ((_view, _mode)) {
      _ when tasks.hasError && !tasks.hasValue => HudErrorState(
        detail: tasks.error,
        onRetry: () => ref.invalidate(tasksInRangeProvider),
      ),
      _ when tasks.isLoading && !tasks.hasValue => const HudLoading(
        text: S.loading,
      ),
      (PlanView.week, _) => WeekView(
        weekStart: week0,
        tasks: list,
        today: today,
        onOpenDay: (d) => setState(() {
          _day = d;
          _view = PlanView.day;
        }),
      ),
      (PlanView.day, DayMode.grid) => DayGrid(
        key: ValueKey(day),
        day: day,
        tasks: list,
      ),
      (PlanView.day, DayMode.list) => _DayList(
        groups: groupDay(
          dayTasks: list,
          carriedOver: carried.value ?? const [],
          day: day,
          today: today,
        ),
        day: day,
        today: today,
      ),
    };

    Widget page = Padding(
      padding: EdgeInsets.fromLTRB(pad, pad, pad, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          const SizedBox(height: Sp.s3),
          quickAdd,
          const SizedBox(height: Sp.s3),
          Expanded(child: body),
        ],
      ),
    );

    page = CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN): () {
          if (!_textFocused()) openTaskEditor(context, date: day);
        },
      },
      child: Focus(autofocus: true, child: page),
    );

    if (!compact) return page;
    return Stack(
      children: [
        Positioned.fill(child: page),
        Positioned(
          right: Sp.s4,
          bottom: compact ? bottomInset(context) - Sp.s3 : Sp.s4,
          child: _Fab(onTap: () => openTaskEditor(context, date: day)),
        ),
      ],
    );
  }
}

class _DayList extends ConsumerWidget {
  const _DayList({
    required this.groups,
    required this.day,
    required this.today,
  });
  final DayGroups groups;
  final LocalDate day, today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = HudType.of(context);
    final c = HudColors.of(context);
    final compact = HudTheme.of(context).compact;
    final g = groups;
    final total = g.open.length + g.done.length;
    var i = 0;
    Widget row(PlannerTask x, {bool showDate = false}) => StaggerIn(
      key: ValueKey(x.id),
      index: i++,
      child: TaskRow(
        task: x,
        showDate: showDate,
        onOpen: () => openTask(context, x),
      ),
    );

    if (total == 0 && g.carried.isEmpty && g.skipped.isEmpty) {
      return HudEmptyState(
        text: S.noTasks,
        hint: S.noTasksHint,
        model: 'calendar_block',
        action: HudButton(
          label: S.newTask,
          onPressed: () => openTaskEditor(context, date: day),
        ),
      );
    }

    return ListView(
      key: PageStorageKey('plan-day-${day.key}'),
      padding: EdgeInsets.only(
        bottom: bottomInset(context) + (compact ? 64 : 0),
      ),
      children: [
        HudPanel(
          title: day == today
              ? S.planDay
              : '${S.planDay} // ${day.key.substring(5)}',
          lamp: total > 0 && g.open.isEmpty ? LampState.live : LampState.idle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TickUp(
                value: g.done.length.toDouble(),
                builder: (v) => HudText(
                  total > 0 && g.open.isEmpty
                      ? '${S.dayClear} ${v.round()}/$total'
                      : '${S.done} ${v.round()}/$total',
                  style: t.h2,
                  color: total > 0 && g.open.isEmpty ? c.live : null,
                  glow: GlowLevel.g2,
                ),
              ),
              const SizedBox(height: Sp.s2),
              SegmentedBar(value: total == 0 ? 0 : g.done.length / total),
              if (g.carried.isNotEmpty) ...[
                GroupHeader(
                  label: S.carriedOver,
                  count: g.carried.length,
                  alarm: true,
                  action: g.carried.length < 2
                      ? null
                      : HudChip(
                          label: S.skipAll,
                          onTap: () =>
                              setTasksSkipped(context, ref, g.carried, true),
                        ),
                ),
                for (final x in g.carried) row(x, showDate: true),
              ],
              if (g.open.isNotEmpty) ...[
                GroupHeader(
                  label: day == today ? S.groupToday : S.groupDay,
                  count: g.open.length,
                ),
                for (final x in g.open) row(x),
              ],
              if (g.done.isNotEmpty) ...[
                GroupHeader(label: S.groupDone, count: g.done.length),
                for (final x in g.done) row(x),
              ],
              if (g.skipped.isNotEmpty) ...[
                GroupHeader(label: S.groupSkipped, count: g.skipped.length),
                for (final x in g.skipped) row(x),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _NavBtn extends StatelessWidget {
  const _NavBtn({required this.icon, required this.label, required this.onTap});
  final HudIconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final size = HudTheme.of(context).compact ? 48.0 : 40.0;
    return Interactive(
      onTap: onTap,
      semanticLabel: label,
      builder: (context, s) => CustomPaint(
        painter: ChamferFramePainter(
          fill: s.pressed
              ? c.primaryHot.withValues(alpha: 0.2)
              : c.bg.withValues(alpha: 0),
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

class _Fab extends StatelessWidget {
  const _Fab({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    return Interactive(
      onTap: onTap,
      semanticLabel: S.newTask,
      builder: (context, s) => CustomPaint(
        painter: ChamferFramePainter(
          fill: s.pressed ? c.primary : c.primaryHot,
          frame: c.primaryHot,
          frameWidth: Stroke.heavy,
          cut: Chamfer.m,
          corners: Corners.signature,
          glow: effectiveGlow(context, GlowLevel.g2),
        ),
        child: SizedBox.square(
          dimension: 56,
          child: Center(
            child: HudIcon(HudIconData.add, color: c.onFill, size: 24),
          ),
        ),
      ),
    );
  }
}
