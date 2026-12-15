import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/settings.dart';
import '../../data/models.dart';
import '../../domain/attendance_math.dart';
import '../../domain/dates.dart';
import '../../domain/habit_logic.dart';
import '../../domain/rank.dart';
import '../../domain/repeat_rule.dart' show weekdayNames;
import '../../domain/stats.dart';
import '../../effects/motion_widgets.dart';
import '../../effects/rank_slam.dart' show rankColor;
import '../../l10n/strings.dart';
import '../../render3d/model_view.dart';
import '../../theme/glow.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_panel.dart';
import '../../widgets/scope_chart.dart';
import '../attendance/attendance_screen.dart' show allAttendanceProvider;
import '../habits/habit_actions.dart' show accentColor;
import '../habits/habit_providers.dart';
import 'package:go_router/go_router.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_states.dart';
import '../planner/planner_providers.dart' show subjectsProvider;
import 'stats_providers.dart';

enum StatsTab { overview, habits, study, attendance, rank }

/// 06 STATS (spec 16.7). Every number is computed from the stored records.
class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key});
  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  StatsTab _tab = StatsTab.overview;

  @override
  Widget build(BuildContext context) {
    final compact = HudTheme.of(context).compact;
    final pad = compact ? Sp.s3 : Sp.s5;
    final today = ref.watch(todayProvider).value;
    final habits = ref.watch(habitHistoriesProvider);
    if (today == null || habits == null) {
      return const Center(child: HudLoading(text: S.loading));
    }
    final body = switch (_tab) {
      StatsTab.overview => _Overview(today: today, habits: habits),
      StatsTab.habits => _HabitsTab(today: today),
      StatsTab.study => _StudyTab(today: today),
      StatsTab.attendance => const _AttendanceTab(),
      StatsTab.rank => _RankTab(today: today),
    };
    return ListView(
      key: PageStorageKey('stats-${_tab.name}'),
      padding: EdgeInsets.fromLTRB(pad, pad, pad, Sp.s6),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FittedBox(
            child: HudSegmented<StatsTab>(
              options: const {
                StatsTab.overview: S.tabOverview,
                StatsTab.habits: S.tabHabits,
                StatsTab.study: S.tabStudy,
                StatsTab.attendance: S.tabAttendance,
                StatsTab.rank: S.tabRank,
              },
              selected: _tab,
              onChanged: (v) => setState(() => _tab = v),
            ),
          ),
        ),
        const SizedBox(height: Sp.s4),
        KeyedSubtree(key: ValueKey(_tab), child: body),
      ],
    );
  }
}

/// Lays panels out in two columns on wide screens, one on phones.
class _Grid extends StatelessWidget {
  const _Grid(this.children);
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1200;
    final gap = HudTheme.of(context).compact ? Sp.s3 : Sp.s4;
    final items = [
      for (final (i, w) in children.indexed) StaggerIn(index: i, child: w),
    ];
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final w in items)
            Padding(
              padding: EdgeInsets.only(bottom: gap),
              child: w,
            ),
        ],
      );
    }
    final left = <Widget>[], right = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      (i.isEven ? left : right).add(
        Padding(
          padding: EdgeInsets.only(bottom: gap),
          child: items[i],
        ),
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: left,
          ),
        ),
        SizedBox(width: gap),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: right,
          ),
        ),
      ],
    );
  }
}

class _Big extends StatelessWidget {
  const _Big(this.label, this.value, this.color);
  final String label, value;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final t = HudType.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        HudText(label, style: t.caption),
        HudText(value, style: t.h1, color: color, glow: GlowLevel.g2),
      ],
    );
  }
}

// ---------------------------------------------------------------- overview

class _Overview extends ConsumerWidget {
  const _Overview({required this.today, required this.habits});
  final LocalDate today;
  final List<HabitHistory> habits;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final ws = ref.watch(weekStartProvider);
    final streaks = ref.watch(overallStreaksProvider);
    final sessions =
        ref.watch(yearSessionsProvider).value ?? const <StudySession>[];
    final tasks = ref.watch(recentTasksProvider).value ?? const <PlannerTask>[];
    final from30 = today.addDays(-29);
    final habitsDone = habits.fold<int>(
      0,
      (a, h) =>
          a +
          h.completed
              .where((d) => !d.isBefore(from30) && !d.isAfter(today))
              .length,
    );
    final tasksDone = tasks
        .where((x) => x.done && x.date != null && !x.date!.isBefore(from30))
        .length;
    final studyMs = sessions
        .where((s) => !s.date.isBefore(from30))
        .fold<int>(0, (a, s) => a + s.accumulatedMs);

    final w0 = today.startOfWeek(ws);
    final labels = [
      for (var i = 0; i < 7; i++) weekdayNames[w0.addDays(i).weekday - 1],
    ];
    List<double?> week(LocalDate start) => [
      for (var i = 0; i < 7; i++)
        start.addDays(i).isAfter(today)
            ? null
            : (dayRatio(habits, start.addDays(i)) ?? 0) * 100,
    ];

    return _Grid([
      HudPanel(
        title: S.heatmapYear,
        lamp: LampState.live,
        child: YearHeatmap(
          today: today,
          ratio: (d) => dayRatio(habits, d),
          weekStart: ws,
          color: c.live,
        ),
      ),
      HudPanel(
        title: S.thisVsLast,
        child: ScopeChart(
          xLabels: labels,
          yMax: 100,
          format: (v) => '${v.round()}%',
          series: [
            ChartSeries(S.thisWeek, c.live, week(w0)),
            ChartSeries(S.lastWeek, c.primary, week(w0.addDays(-7))),
          ],
        ),
      ),
      HudPanel(
        title: S.streaks,
        lamp: (streaks?.current ?? 0) > 0 ? LampState.live : LampState.idle,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: Sp.s6,
              children: [
                _Big(S.current, '${streaks?.current ?? 0}D', c.live),
                _Big(S.best, '${streaks?.best ?? 0}D', c.title),
                ModelView(
                  'trophy',
                  color: c.title,
                  size: 64,
                  interactive: false,
                ),
              ],
            ),
            const SizedBox(height: Sp.s3),
            HudText(S.streakHistory, style: t.label, color: c.title),
            const SizedBox(height: Sp.s1),
            if (streaks == null || streaks.runs.isEmpty)
              HudText(S.noStreaks, style: t.caption),
            for (final r in (streaks?.runs ?? const <StreakRun>[]).take(8))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: HudText(
                        '${r.start.key}  ..  ${r.end.key}',
                        style: t.caption,
                      ),
                    ),
                    HudText(
                      '${r.length}D',
                      style: t.label,
                      color: c.primaryHot,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      HudPanel(
        title: '${S.totals} // 30D',
        child: Wrap(
          spacing: Sp.s6,
          runSpacing: Sp.s3,
          children: [
            _Big(S.habitsDone, '$habitsDone', c.live),
            _Big(S.tasksDone, '$tasksDone', c.primary),
            _Big(S.studyHours, (studyMs / 3600000).toStringAsFixed(1), c.info),
          ],
        ),
      ),
    ]);
  }
}

// ------------------------------------------------------------------ habits

class _HabitsTab extends ConsumerStatefulWidget {
  const _HabitsTab({required this.today});
  final LocalDate today;
  @override
  ConsumerState<_HabitsTab> createState() => _HabitsTabState();
}

class _HabitsTabState extends ConsumerState<_HabitsTab> {
  String? _id;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final views = ref.watch(habitViewsProvider).value ?? const <HabitView>[];
    final ws = ref.watch(weekStartProvider);
    final today = widget.today;
    if (views.isEmpty) {
      return HudEmptyState(
        text: S.noHabits,
        hint: S.noStatsHint,
        model: 'trophy',
        compact: true,
        action: HudButton.secondary(
          label: S.openHabits,
          onPressed: () => context.go('/habits'),
        ),
      );
    }
    final sel = views.firstWhere((v) => v.id == _id, orElse: () => views.first);
    final col = accentColor(c, sel.habit.accent);

    // Weekly completion % over 12 weeks.
    final w0 = today.startOfWeek(ws);
    final weeks = [for (var i = 11; i >= 0; i--) w0.addDays(-7 * i)];
    double? weekRate(LocalDate s) {
      final end = s.addDays(6).isAfter(today) ? today : s.addDays(6);
      final days = end.daysSince(s) + 1;
      final h = sel.history;
      final r = HabitHistory(
        rule: h.rule,
        start: h.start,
        completed: h.completed.where((d) => !d.isAfter(end)),
        weekStart: ws,
      ).completionRate(end, days);
      return r == null ? null : r * 100;
    }

    final ranked = [...views]
      ..sort(
        (a, b) => (b.history.completionRate(today, 30) ?? -1).compareTo(
          a.history.completionRate(today, 30) ?? -1,
        ),
      );

    return _Grid([
      HudPanel(
        title: S.pickHabit,
        child: Wrap(
          spacing: Sp.s2,
          runSpacing: Sp.s2,
          children: [
            for (final v in views)
              HudChip(
                label: v.habit.name,
                selected: v.id == sel.id,
                onTap: () => setState(() => _id = v.id),
              ),
          ],
        ),
      ),
      HudPanel(
        title:
            '${sel.habit.name.toUpperCase()} // ${S.heatmapYear.split(' // ').last}',
        lamp: sel.doneToday ? LampState.live : LampState.idle,
        child: YearHeatmap(
          today: today,
          weekStart: ws,
          color: col,
          ratio: (d) {
            if (d.isBefore(sel.habit.startDate)) return null;
            final e = sel.entries[d];
            if (e == null) {
              return sel.rule.isDueOn(d) && !sel.rule.isQuota ? 0 : null;
            }
            return goalProgress(
              sel.habit.goalType,
              sel.habit.goalTarget,
              e.value,
            );
          },
        ),
      ),
      HudPanel(
        title: S.habitCompletion,
        child: ScopeChart(
          kind: ChartKind.bar,
          yMax: 100,
          format: (v) => '${v.round()}%',
          xLabels: [for (final w in weeks) w.key.substring(5)],
          series: [
            ChartSeries(sel.habit.name.toUpperCase(), col, [
              for (final w in weeks) weekRate(w),
            ]),
          ],
        ),
      ),
      HudPanel(
        title: S.habitRanking,
        child: Column(
          children: [
            for (final v in ranked)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    SizedBox(
                      width: 130,
                      child: HudText(
                        v.habit.name,
                        style: t.caption,
                        upper: false,
                        maxLines: 1,
                        color: accentColor(c, v.habit.accent),
                      ),
                    ),
                    Expanded(
                      child: SegmentedBar(
                        value: v.history.completionRate(today, 30) ?? 0,
                      ),
                    ),
                    const SizedBox(width: Sp.s2),
                    SizedBox(
                      width: 48,
                      child: HudText(
                        v.history.completionRate(today, 30) == null
                            ? '--'
                            : '${(v.history.completionRate(today, 30)! * 100).round()}%',
                        style: t.caption,
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ]);
  }
}

// ------------------------------------------------------------------- study

class _StudyTab extends ConsumerWidget {
  const _StudyTab({required this.today});
  final LocalDate today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final sessions =
        ref.watch(yearSessionsProvider).value ?? const <StudySession>[];
    final subjects = {
      for (final s in ref.watch(subjectsProvider).value ?? const <Subject>[])
        s.id: s,
    };
    final days = [for (var i = 13; i >= 0; i--) today.addDays(-i)];
    final perDay = {for (final d in days) d: 0.0};
    for (final s in sessions) {
      if (perDay.containsKey(s.date)) {
        perDay[s.date] = perDay[s.date]! + s.accumulatedMs / 60000;
      }
    }
    final from30 = today.addDays(-29);
    final recent = sessions.where((s) => !s.date.isBefore(from30)).toList();
    final per = <String, int>{};
    for (final s in recent) {
      per[s.subjectId] = (per[s.subjectId] ?? 0) + s.accumulatedMs;
    }
    final order = per.keys.toList()..sort((a, b) => per[b]! - per[a]!);
    final maxMs = order.isEmpty ? 1 : per[order.first]!;
    final pomos = recent.where((s) => s.mode == StudyMode.pomodoro).length;

    return _Grid([
      HudPanel(
        title: S.minutesPerDay,
        lamp: LampState.live,
        child: ScopeChart(
          kind: ChartKind.bar,
          xLabels: [for (final d in days) d.key.substring(8)],
          series: [
            ChartSeries('MIN', c.live, [for (final d in days) perDay[d]]),
          ],
        ),
      ),
      HudPanel(
        title: S.perSubject30,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Big(S.pomodoros, '$pomos', c.primaryHot),
            const SizedBox(height: Sp.s3),
            if (order.isEmpty) HudText(S.noSessions, style: t.caption),
            for (final id in order)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    SizedBox(
                      width: 110,
                      child: HudText(
                        subjects[id]?.name ?? '--',
                        style: t.caption,
                        maxLines: 1,
                        color: subjects[id] == null
                            ? c.dim
                            : accentColor(c, subjects[id]!.accent),
                      ),
                    ),
                    Expanded(child: SegmentedBar(value: per[id]! / maxMs)),
                    const SizedBox(width: Sp.s2),
                    SizedBox(
                      width: 56,
                      child: HudText(
                        '${per[id]! ~/ 60000}M',
                        style: t.caption,
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ]);
  }
}

// -------------------------------------------------------------- attendance

class _AttendanceTab extends ConsumerWidget {
  const _AttendanceTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final days =
        ref.watch(allAttendanceProvider).value ?? const <AttendanceDay>[];
    final sum = ref.watch(attendanceSummaryProvider);
    final ws = ref.watch(weekStartProvider);
    final target = (sum?.target ?? 0.75);
    final weeks = weeklyReport(
      days,
      target: target,
      weekStart: ws,
      offDays: AppSettingsScope.of(context).offDays,
    ).where((b) => b.summary.percent != null).toList();
    final w = weeks.length > 12 ? weeks.sublist(weeks.length - 12) : weeks;
    final months = monthlyReport(
      days,
      target: target,
      offDays: AppSettingsScope.of(context).offDays,
    ).where((b) => b.summary.percent != null).toList();
    final m = months.length > 6 ? months.sublist(months.length - 6) : months;
    final band = [ChartBand(target * 100, 'TARGET', c.title)];
    final pct = sum?.percent;
    return _Grid([
      HudPanel(
        title: S.attendOverall,
        lamp: sum != null && sum.belowTarget ? LampState.alarm : LampState.live,
        child: Wrap(
          spacing: Sp.s6,
          runSpacing: Sp.s2,
          children: [
            _Big(
              S.overall,
              pct == null ? '--' : '${pct.toStringAsFixed(1)}%',
              sum != null && sum.belowTarget ? c.alarm : c.live,
            ),
            if (sum != null)
              _Big(
                sum.belowTarget ? S.needLabel : S.canMissLabel,
                sum.belowTarget
                    ? '${sum.needInARow ?? '--'}'
                    : '${sum.canMiss}',
                sum.belowTarget ? c.alarm : c.primary,
              ),
            HudText(S.formula, style: t.caption),
          ],
        ),
      ),
      HudPanel(
        title: S.attendWeekly,
        child: ScopeChart(
          yMax: 100,
          bands: band,
          format: (v) => '${v.round()}%',
          xLabels: [for (final b in w) b.start.key.substring(5)],
          series: [
            ChartSeries('%', c.live, [for (final b in w) b.summary.percent]),
          ],
        ),
      ),
      HudPanel(
        title: S.attendMonthly,
        child: ScopeChart(
          kind: ChartKind.bar,
          yMax: 100,
          bands: band,
          format: (v) => '${v.round()}%',
          xLabels: [for (final b in m) b.start.key.substring(0, 7)],
          series: [
            ChartSeries('%', c.primary, [for (final b in m) b.summary.percent]),
          ],
        ),
      ),
    ]);
  }
}

// -------------------------------------------------------------------- rank

class _RankTab extends ConsumerWidget {
  const _RankTab({required this.today});
  final LocalDate today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final score = ref.watch(styleScoreProvider);
    final snaps =
        ref.watch(rankSnapshotsProvider).value ?? const <RankSnapshot>[];
    final last = snaps.length > 60 ? snaps.sublist(snaps.length - 60) : snaps;
    final changes = <(RankSnapshot, String)>[];
    for (var i = 1; i < snaps.length; i++) {
      if (snaps[i].rank != snaps[i - 1].rank) {
        changes.add((snaps[i], snaps[i - 1].rank));
      }
    }
    final bands = [
      for (final r in Rank.values.skip(1))
        ChartBand(r.minScore.toDouble(), r.label, rankColor(c, r)),
    ];
    return _Grid([
      if (score != null)
        HudPanel.hero(
          title: S.rank,
          child: Row(
            children: [
              ModelView(
                'rank_${score.rank.name}',
                color: rankColor(c, score.rank),
                size: 110,
                glow: score.rank == Rank.sss ? GlowLevel.g3 : GlowLevel.g2,
              ),
              const SizedBox(width: Sp.s3),
              Glow(
                level: GlowLevel.g3,
                child: Text(
                  score.rank.label,
                  style: t.display.style.copyWith(
                    color: rankColor(c, score.rank),
                  ),
                ),
              ),
              const SizedBox(width: Sp.s5),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    HudText('${S.score} ${score.display}', style: t.h2),
                    const SizedBox(height: Sp.s2),
                    SegmentedBar(value: score.toNext, segments: 10),
                    const SizedBox(height: Sp.s1),
                    HudText(
                      score.rank.next == null
                          ? S.maxRank
                          : S.nextRank(
                              score.rank.next!.label,
                              score.rank.next!.minScore,
                            ),
                      style: t.caption,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      if (score != null)
        HudPanel(
          title: S.scoreParts,
          child: Column(
            children: [
              for (final e in score.parts.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 72,
                        child: HudText(e.key, style: t.caption),
                      ),
                      Expanded(
                        child: SegmentedBar(
                          value:
                              e.value /
                              (100 *
                                  switch (e.key) {
                                    'C7' => kWeightConsistency7,
                                    'C30' => kWeightConsistency30,
                                    'STREAK' => kWeightStreak,
                                    'STUDY' => kWeightStudy,
                                    _ => kWeightAttendance,
                                  }),
                        ),
                      ),
                      const SizedBox(width: Sp.s2),
                      SizedBox(
                        width: 48,
                        child: HudText(
                          e.value.toStringAsFixed(1),
                          style: t.caption,
                          textAlign: TextAlign.right,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      HudPanel(
        title: S.scoreHistory,
        child: last.length < 2
            ? HudText(S.noRankHistory, style: t.caption)
            : ScopeChart(
                yMax: 100,
                bands: bands,
                xLabels: [for (final s in last) s.date.key.substring(5)],
                series: [
                  ChartSeries(S.score, c.live, [for (final s in last) s.score]),
                ],
              ),
      ),
      HudPanel(
        title: S.rankLog,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (changes.isEmpty) HudText(S.noRankHistory, style: t.caption),
            for (final (s, prev) in changes.reversed.take(12))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(child: HudText(s.date.key, style: t.caption)),
                    HudText(
                      '$prev -> ${s.rank}',
                      style: t.label,
                      color:
                          Rank.values.indexWhere((r) => r.label == s.rank) >
                              Rank.values.indexWhere((r) => r.label == prev)
                          ? c.live
                          : c.alarm,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ]);
  }
}
