import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/settings.dart';
import '../../data/models.dart';
import '../../domain/dates.dart';
import '../../domain/repeat_rule.dart' show weekdayNames;
import '../../l10n/strings.dart';
import '../../theme/chamfer.dart';
import '../../theme/glow.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../effects/tab_switcher.dart' show RiseTransition;
import '../../theme/motion.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_states.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_icons.dart';
import '../../widgets/hud_panel.dart';
import '../../widgets/interactive.dart';
import '../../widgets/paint_utils.dart';
import '../../effects/motion_widgets.dart';
import 'habit_detail.dart';
import 'habit_editor.dart';
import 'habit_providers.dart';
import 'habit_row.dart';
import 'habit_today.dart';

enum HabitTab { today, all, archive }

/// 02 HABITS (spec 16.3): TODAY / ALL / ARCHIVE, a detail side panel on
/// wide screens and a pushed page on phones. `N` creates a habit.
class HabitsScreen extends ConsumerStatefulWidget {
  const HabitsScreen({super.key});

  @override
  ConsumerState<HabitsScreen> createState() => _HabitsScreenState();
}

class _HabitsScreenState extends ConsumerState<HabitsScreen> {
  HabitTab _tab = HabitTab.today;
  String? _selected;
  LocalDate? _day;

  bool _textFocused() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    return ctx != null &&
        ctx.findAncestorStateOfType<EditableTextState>() != null;
  }

  void _open(BuildContext context, String id, bool wide) {
    if (wide) {
      setState(() => _selected = _selected == id ? null : id);
    } else {
      Navigator.of(context).push(
        PageRouteBuilder<void>(
          pageBuilder: (ctx, a, b) => HabitDetailPage(habitId: id),
          transitionDuration: Motion.slow,
          reverseTransitionDuration: Motion.normal,
          transitionsBuilder: (ctx, a, b, child) =>
              RiseTransition(animation: a, child: child),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = HudTheme.of(context).compact;
    final width = MediaQuery.sizeOf(context).width;
    final sidePanel = width >= 1200;
    final pad = compact ? Sp.s3 : Sp.s5;

    final list = _HabitList(
      tab: _tab,
      selected: sidePanel ? _selected : null,
      selectedDay: _day,
      onDayChanged: (d) => setState(() => _day = d),
      onOpen: (id) => _open(context, id, sidePanel),
    );

    final header = Wrap(
      spacing: Sp.s4,
      runSpacing: Sp.s3,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        HudSegmented<HabitTab>(
          options: const {
            HabitTab.today: S.tabToday,
            HabitTab.all: S.tabAll,
            HabitTab.archive: S.tabArchive,
          },
          selected: _tab,
          onChanged: (v) => setState(() => _tab = v),
        ),
        if (!compact)
          HudButton(
            label: S.newHabit,
            onPressed: () => openHabitEditor(context),
          ),
      ],
    );

    Widget body = Padding(
      padding: EdgeInsets.fromLTRB(pad, pad, pad, 0),
      child: sidePanel
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      header,
                      const SizedBox(height: Sp.s4),
                      Expanded(child: list),
                    ],
                  ),
                ),
                const SizedBox(width: Sp.s4),
                SizedBox(
                  width: 440,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: Sp.s5),
                    child: _selected == null
                        ? HudPanel.flat(
                            child: HudText(
                              S.selectHabit,
                              style: HudType.of(context).caption,
                            ),
                          )
                        : HabitDetail(
                            key: ValueKey(_selected),
                            habitId: _selected!,
                            onGone: () => setState(() => _selected = null),
                          ),
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                header,
                const SizedBox(height: Sp.s3),
                Expanded(child: list),
              ],
            ),
    );

    body = CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN): () {
          if (!_textFocused()) openHabitEditor(context);
        },
      },
      child: Focus(autofocus: true, child: body),
    );

    if (!compact) return body;
    return Stack(
      children: [
        Positioned.fill(child: body),
        Positioned(
          right: Sp.s4,
          bottom: compact ? bottomInset(context) - Sp.s3 : Sp.s4,
          child: _Fab(onTap: () => openHabitEditor(context)),
        ),
      ],
    );
  }
}

class _HabitList extends ConsumerWidget {
  const _HabitList({
    required this.tab,
    required this.onOpen,
    this.selected,
    this.selectedDay,
    this.onDayChanged,
  });
  final HabitTab tab;
  final ValueChanged<String> onOpen;
  final String? selected;
  final LocalDate? selectedDay;
  final ValueChanged<LocalDate?>? onDayChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = HudType.of(context);
    final compact = HudTheme.of(context).compact;
    final views = ref.watch(habitViewsProvider);
    if (views.hasError && !views.hasValue) {
      return HudErrorState(
        detail: views.error,
        onRetry: () => ref.invalidate(habitViewsProvider),
      );
    }
    if (views.isLoading) return const HudLoading(text: S.loading);

    if (tab == HabitTab.archive) {
      final archived =
          ref.watch(archivedHabitsProvider).value ?? const <Habit>[];
      if (archived.isEmpty) {
        return const HudEmptyState(
          text: S.archiveEmpty,
          hint: S.archiveEmptyHint,
          model: 'trophy',
        );
      }
      return ListView(
        key: const PageStorageKey('habits-archive'),
        padding: EdgeInsets.only(
          bottom: bottomInset(context) + (compact ? 64 : 0),
        ),
        children: [
          HudPanel(
            title: S.habitsArchive,
            child: Column(
              children: [
                for (final (i, h) in archived.indexed)
                  if (ref.watch(habitViewProvider(h.id!)) case final v?)
                    StaggerIn(
                      key: ValueKey('a-${h.id}'),
                      index: i,
                      child: HabitRow(
                        view: v,
                        showControl: false,
                        selected: selected == h.id,
                        onOpen: () => onOpen(h.id!),
                      ),
                    ),
              ],
            ),
          ),
        ],
      );
    }

    final all = views.value ?? const <HabitView>[];
    if (all.isEmpty) {
      return HudEmptyState(
        text: S.noHabits,
        hint: S.noHabitsHint,
        model: 'flame',
        action: HudButton(
          label: S.newHabit,
          onPressed: () => openHabitEditor(context),
        ),
      );
    }

    if (tab == HabitTab.all) {
      return ListView(
        key: const PageStorageKey('habits-all'),
        padding: EdgeInsets.only(
          bottom: bottomInset(context) + (compact ? 64 : 0),
        ),
        children: [
          HudPanel(
            title: S.habitsAll,
            child: Column(
              children: [
                for (final (i, v) in all.indexed)
                  StaggerIn(
                    key: ValueKey('l-${v.id}'),
                    index: i,
                    child: HabitRow(
                      view: v,
                      showControl: false,
                      selected: selected == v.id,
                      onOpen: () => onOpen(v.id),
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
    }

    final today = ref.watch(todayProvider).value;
    if (today == null) return const HudLoading(text: S.loading);
    final activeDay = selectedDay ?? today;
    final backfill = AppSettingsScope.of(context).backfillDays;
    final editable =
        !activeDay.isAfter(today) &&
        !activeDay.isBefore(today.addDays(-backfill));

    final due = all.where((v) => v.dueOn(activeDay)).toList()
      // Completed habits sink to the bottom.
      ..sort(
        (a, b) => (a.doneOn(activeDay) ? 1 : 0) - (b.doneOn(activeDay) ? 1 : 0),
      );
    final done = due.where((v) => v.doneOn(activeDay)).length;
    final dayTitle = activeDay == today
        ? S.todayProgress
        : '${weekdayNames[activeDay.weekday - 1]} ${activeDay.key}';

    return ListView(
      key: const PageStorageKey('habits-today'),
      padding: EdgeInsets.only(
        bottom: bottomInset(context) + (compact ? 64 : 0),
      ),
      children: [
        TodayHero(done: done, total: due.length, title: dayTitle),
        const SizedBox(height: Sp.s3),
        WeekStrip(
          views: all,
          today: today,
          selected: activeDay,
          onSelect: (d) => onDayChanged?.call(d == today ? null : d),
        ),
        if (activeDay != today) ...[
          const SizedBox(height: Sp.s2),
          Row(
            children: [
              Expanded(
                child: HudText(
                  '${weekdayNames[activeDay.weekday - 1]} ${activeDay.key}'
                  '${editable ? '' : '  //  PREVIEW'}',
                  style: t.caption,
                ),
              ),
              HudChip(
                label: S.jumpToday,
                onTap: () => onDayChanged?.call(null),
              ),
            ],
          ),
        ],
        const SizedBox(height: Sp.s3),
        if (due.isEmpty)
          HudPanel(
            title: S.habitsToday,
            child: HudText(S.noneDue, style: t.caption),
          )
        else ...[
          for (final (i, v) in due.indexed)
            StaggerIn(
              key: ValueKey('${v.id}-${activeDay.key}'),
              index: i,
              child: HabitCard(
                view: v,
                date: activeDay,
                editable: editable,
                selected: selected == v.id,
                onOpen: () => onOpen(v.id),
              ),
            ),
        ],
      ],
    );
  }
}

/// Square chamfered floating add button (phone).
class _Fab extends StatelessWidget {
  const _Fab({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    return Interactive(
      onTap: onTap,
      semanticLabel: S.newHabit,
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
