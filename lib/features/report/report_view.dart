import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/dates.dart';
import '../../domain/progression.dart';
import '../../domain/rank.dart';
import '../../domain/repeat_rule.dart' show weekdayNames;
import '../../domain/report.dart';
import '../../l10n/strings.dart';
import '../../platform/native_bridge.dart';
import '../../theme/glow.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/glass_backdrop.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_dialog.dart';
import '../../widgets/hud_icons.dart';
import '../../widgets/hud_panel.dart';
import '../../widgets/smooth_charts.dart';
import '../attendance/attendance_screen.dart' show allAttendanceProvider;
import '../habits/habit_providers.dart';
import '../planner/planner_providers.dart' show subjectsProvider;
import '../stats/stats_providers.dart';
import 'story_painter.dart';

typedef ReportKey = (PeriodKind, LocalDate, LocalDate);

/// A period's report, or null while its data is loading.
final reportProvider = Provider.family<PeriodReport?, ReportKey>((ref, k) {
  final today = ref.watch(todayProvider).value;
  final habits = ref.watch(habitHistoriesProvider);
  final sessions = ref.watch(yearSessionsProvider).value;
  final subjects = ref.watch(subjectsProvider).value;
  final attendance = ref.watch(allAttendanceProvider).value;
  final tasks = ref.watch(recentTasksProvider).value;
  final ranks = ref.watch(rankSnapshotsProvider).value;
  if (today == null ||
      habits == null ||
      sessions == null ||
      subjects == null ||
      attendance == null ||
      tasks == null ||
      ranks == null) {
    return null;
  }
  return PeriodReport.build(
    kind: k.$1,
    from: k.$2,
    to: k.$3,
    today: today,
    habits: habits,
    sessions: sessions,
    labels: {for (final s in subjects) s.id!: s.name},
    attendance: attendance,
    tasks: tasks,
    snapshots: ranks,
  );
});

/// Stats > REPORT: any week or month of the last year.
class ReportTab extends ConsumerStatefulWidget {
  const ReportTab({super.key, required this.today});
  final LocalDate today;
  @override
  ConsumerState<ReportTab> createState() => _ReportTabState();
}

class _ReportTabState extends ConsumerState<ReportTab> {
  PeriodKind _kind = PeriodKind.week;
  late LocalDate _day = widget.today;

  @override
  Widget build(BuildContext context) {
    final t = HudType.of(context);
    final c = HudColors.of(context);
    final ws = ref.watch(weekStartProvider);
    final (from, to) = periodAround(_kind, _day, weekStart: ws);
    final r = ref.watch(reportProvider((_kind, from, to)));
    final canNext = to.isBefore(widget.today);
    final canPrev = from.isAfter(widget.today.addDays(-330));
    return HudPanel(
      title: S.reportTitle,
      lamp: LampState.live,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: HudSegmented<PeriodKind>(
              options: const {
                PeriodKind.week: S.weekly,
                PeriodKind.month: S.monthly,
              },
              selected: _kind,
              onChanged: (v) => setState(() {
                _kind = v;
                _day = widget.today;
              }),
            ),
          ),
          const SizedBox(height: Sp.s3),
          Row(
            children: [
              HudIconButton(
                icon: HudIcon(
                  HudIconData.chevronLeft,
                  size: 18,
                  color: c.primary,
                ),
                semanticLabel: S.previous,
                onPressed: canPrev
                    ? () => setState(() => _day = from.addDays(-1))
                    : null,
              ),
              Expanded(
                child: HudText(
                  periodTitle(_kind, from, to),
                  style: t.h2,
                  color: c.title,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                ),
              ),
              HudIconButton(
                icon: HudIcon(
                  HudIconData.chevronRight,
                  size: 18,
                  color: c.primary,
                ),
                semanticLabel: S.next,
                onPressed: canNext
                    ? () => setState(() => _day = to.addDays(1))
                    : null,
              ),
            ],
          ),
          const SizedBox(height: Sp.s4),
          if (r == null)
            const HudLoading(text: S.loading)
          else ...[
            _Summary(report: r),
            const SizedBox(height: Sp.s5),
            Center(
              child: HudButton(
                label: S.saveStory,
                onPressed: r.isEmpty ? null : () => showStory(context, ref, r),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.report});
  final PeriodReport report;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final r = report;
    if (r.isEmpty) {
      return HudText(
        S.emptyPeriod,
        style: t.caption,
        textAlign: TextAlign.center,
      );
    }
    final week = r.kind == PeriodKind.week;
    final word = week ? PeriodWord.week : PeriodWord.month;
    final change = r.percentChange;
    Widget cell(String label, String value) => Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: HudText(value, style: t.h2, maxLines: 1),
        ),
        const SizedBox(height: Sp.s1),
        HudText(
          label,
          style: t.caption,
          textAlign: TextAlign.center,
          maxLines: 1,
        ),
      ],
    );
    Widget cells(List<Widget> w) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (final x in w) Expanded(child: x)],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HudText(
          '${r.percent}%',
          style: t.display,
          color: c.live,
          textAlign: TextAlign.center,
        ),
        HudText(
          '${S.goalsHit}  //  ${change >= 0 ? '+' : ''}$change% ${S.vsLast(word)}',
          style: t.caption,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: Sp.s4),
        if (week)
          DayBars(
            values: [for (final p in r.dayPercent) p.toDouble()],
            labels: [
              for (var i = 0; i < 7; i++)
                weekdayNames[r.from.addDays(i).weekday - 1],
            ],
            format: (v) => '${v.round()}',
            max: 100,
          )
        else
          SmoothCurve(
            key: ValueKey(r.from),
            values: [for (final p in r.dayPercent) p.toDouble()],
            labels: [
              for (var i = 0; i < r.dayPercent.length; i++)
                r.from.addDays(i).key.substring(5),
            ],
            format: (v) => '${v.round()}%',
            max: 100,
          ),
        const SizedBox(height: Sp.s4),
        cells([
          cell(S.focused, hoursText(r.focusMs)),
          cell(S.bestStreak, '${r.bestRun}D'),
          cell(S.attended, '${r.attendancePercent ?? 0}%'),
        ]),
        const SizedBox(height: Sp.s4),
        cells([
          cell(S.topFocus, r.topLabel ?? '-'),
          cell(S.tasksDone, '${r.tasksDone}'),
          cell(S.rank, r.rank ?? '-'),
        ]),
      ],
    );
  }
}

/// The background photo at story size; null if it cannot be decoded.
final storyPhotoProvider = FutureProvider<ui.Image?>((ref) async {
  try {
    final data = await rootBundle.load(GlassBackdrop.asset);
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(),
      targetHeight: 1920,
    );
    return (await codec.getNextFrame()).image;
  } catch (_) {
    return null;
  }
});

/// Shows the story image with SAVE (and SHARE on Android).
Future<void> showStory(
  BuildContext context,
  WidgetRef ref,
  PeriodReport report, {
  String? title,
}) => showHudDialog<void>(
  context: context,
  title: title ?? (report.kind == PeriodKind.week ? S.recapWeek : S.recapMonth),
  body: _StoryBody(report: report),
  actions: const [],
);

class _StoryBody extends ConsumerStatefulWidget {
  const _StoryBody({required this.report});
  final PeriodReport report;
  @override
  ConsumerState<_StoryBody> createState() => _StoryBodyState();
}

class _StoryBodyState extends ConsumerState<_StoryBody> {
  bool _busy = false;

  Future<void> _run(StoryPainter p, {required bool share}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final r = widget.report;
    final name = 'redline_${r.kind.name}_${r.to.key}.png';
    try {
      final png = await renderStoryPng(p);
      var saved = false;
      if (share) {
        await NativeBridge.shareImage(png, name);
      } else {
        saved = await NativeBridge.saveImage(png, name);
      }
      if (saved && mounted) showHudToast(context, S.storySaved);
    } catch (e) {
      debugPrint('[story] $e');
      if (mounted) showHudToast(context, S.storyFailed, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final photo = ref.watch(storyPhotoProvider);
    final day = ref.watch(clockProvider).today();
    final rank = Rank.values
        .where((r) => r.label == widget.report.rank)
        .firstOrNull;
    final p = StoryPainter(
      report: widget.report,
      photo: photo.value,
      level: ref.watch(levelProvider).level,
      remark: rankRemark(rank ?? Rank.d, day),
    );
    final h = (MediaQuery.sizeOf(context).height * 0.56).clamp(240.0, 620.0);
    final ready = !_busy && !photo.isLoading;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: RepaintBoundary(
            child: CustomPaint(size: Size(h * 9 / 16, h), painter: p),
          ),
        ),
        const SizedBox(height: Sp.s4),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: Sp.s3,
          runSpacing: Sp.s2,
          children: [
            HudButton(
              label: S.saveStory,
              onPressed: ready ? () => _run(p, share: false) : null,
            ),
            if (NativeBridge.isAndroid)
              HudButton.secondary(
                label: S.shareStory,
                onPressed: ready ? () => _run(p, share: true) : null,
              ),
            HudButton.secondary(
              label: S.close,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ recaps

/// Off in tests; main.dart turns it on.
final recapsEnabledProvider = Provider<bool>((ref) => false);

const kSeenWeekKey = 'local.recap.week', kSeenMonthKey = 'local.recap.month';

/// Shows the weekly recap on Sundays and the monthly one on the 1st, once
/// each. If the app was closed that day, on the next launch.
class RecapWatcher extends ConsumerStatefulWidget {
  const RecapWatcher({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<RecapWatcher> createState() => _RecapWatcherState();
}

class _RecapWatcherState extends ConsumerState<RecapWatcher> {
  Timer? _timer;
  LocalDate? _checked;
  bool _busy = false;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _check(LocalDate today) async {
    if (_busy) return;
    _busy = true;
    final repo = ref.read(settingsRepositoryProvider);
    try {
      final due = dueRecaps(
        today,
        seenWeek: await repo.get(kSeenWeekKey),
        seenMonth: await repo.get(kSeenMonthKey),
      );
      for (final d in due) {
        final key = (d.kind, d.from, d.to);
        PeriodReport? r;
        // Data streams may still be opening right after launch.
        for (var i = 0; i < 40 && mounted; i++) {
          r = ref.read(reportProvider(key));
          if (r != null) break;
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
        if (!mounted || r == null) return;
        if (r.isEmpty) continue;
        await repo.set(
          d.kind == PeriodKind.week ? kSeenWeekKey : kSeenMonthKey,
          d.key,
        );
        if (!mounted) return;
        await showStory(context, ref, r);
        if (!mounted) return;
      }
      _checked = today;
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider).value;
    if (ref.watch(recapsEnabledProvider) &&
        today != null &&
        today != _checked) {
      // Keep the data warm, and let the boot screen finish first.
      for (final d in dueRecaps(today)) {
        ref.watch(reportProvider((d.kind, d.from, d.to)));
      }
      _timer ??= Timer(const Duration(milliseconds: 2500), () {
        _timer = null;
        if (mounted) _check(today);
      });
    }
    return widget.child;
  }
}
