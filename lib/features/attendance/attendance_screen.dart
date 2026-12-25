import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/settings.dart';
import '../../audio/sound_service.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/attendance_math.dart';
import '../../domain/dates.dart';
import '../../domain/repeat_rule.dart' show weekdayNames;
import '../../effects/shake.dart';
import '../../l10n/strings.dart';
import '../../theme/chamfer.dart';
import '../../theme/glow.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_states.dart';
import '../../widgets/hud_dialog.dart';
import '../../widgets/hud_icons.dart';
import '../../widgets/hud_panel.dart';
import '../../widgets/interactive.dart';
import '../../widgets/paint_utils.dart';
import '../habits/habit_providers.dart' show todayProvider, weekStartProvider;

final allAttendanceProvider = StreamProvider<List<AttendanceDay>>((ref) {
  // Every record, oldest first; the overall percentage spans all of them.
  return ref
      .watch(attendanceRepositoryProvider)
      .watchRange(const LocalDate(1970, 1, 1), const LocalDate(9999, 12, 31));
});

String statusLabel(AttendanceStatus s) => switch (s) {
  AttendanceStatus.present => S.present,
  AttendanceStatus.absent => S.absent,
  AttendanceStatus.excused => S.excused,
  AttendanceStatus.holiday => S.holiday,
};

Color statusColor(HudColors c, AttendanceStatus s) => switch (s) {
  AttendanceStatus.present => c.live,
  AttendanceStatus.absent => c.alarm,
  AttendanceStatus.excused => c.info,
  AttendanceStatus.holiday => c.dim,
};

/// 04 ATTEND (spec 16.5).
class AttendanceScreen extends ConsumerStatefulWidget {
  const AttendanceScreen({super.key});

  @override
  ConsumerState<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends ConsumerState<AttendanceScreen> {
  LocalDate? _month;

  Future<void> _set(LocalDate d, AttendanceStatus? s) async {
    final repo = ref.read(attendanceRepositoryProvider);
    SoundScope.of(context).play(Sfx.uiClick);
    if (s == null) {
      await repo.clear(d);
    } else {
      await repo.setStatus(d, s);
    }
    if (mounted && s == AttendanceStatus.present) Shaker.shake(context);
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppSettingsScope.of(context);
    final compact = HudTheme.of(context).compact;
    final today = ref.watch(todayProvider).value;
    final days = ref.watch(allAttendanceProvider);
    if (days.hasError) {
      return HudErrorState(
        detail: days.error,
        onRetry: () => ref.invalidate(allAttendanceProvider),
      );
    }
    if (today == null || days.isLoading) {
      return const Center(child: HudLoading(text: S.loading));
    }
    final list = days.value ?? const <AttendanceDay>[];
    final byDate = {for (final d in list) d.date: d.status};
    final target = settings.targetPercent / 100;
    final off = settings.offDays;
    final summary = AttendanceSummary.of(list, target: target, offDays: off);
    final month = _month ?? today.startOfMonth;
    final gap = compact ? Sp.s3 : Sp.s4;

    final todayPanel = _TodayPanel(
      today: today,
      status: byDate[today],
      isOffDay: off.contains(today.weekday),
      onSet: (s) => _set(today, s == byDate[today] ? null : s),
    );
    final pctPanel = _PercentPanel(
      summary: summary,
      targetPercent: settings.targetPercent,
    );
    final calendar = _MonthPanel(
      month: month,
      today: today,
      byDate: byDate,
      offDays: off,
      weekStart: ref.watch(weekStartProvider),
      onMonth: (m) => setState(() => _month = m),
      onDay: (d) => _pickStatus(d, byDate[d]),
    );
    final report = _ReportPanel(
      days: list,
      target: target,
      offDays: off,
      weekStart: ref.watch(weekStartProvider),
    );

    final wide = MediaQuery.sizeOf(context).width >= 1200;
    return ListView(
      key: const PageStorageKey('attendance'),
      padding: EdgeInsets.all(
        compact ? Sp.s3 : Sp.s5,
      ).copyWith(bottom: bottomInset(context)),
      children: wide
          ? [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: todayPanel),
                  SizedBox(width: gap),
                  Expanded(child: pctPanel),
                ],
              ),
              SizedBox(height: gap),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: calendar),
                  SizedBox(width: gap),
                  Expanded(child: report),
                ],
              ),
            ]
          : [
              todayPanel,
              SizedBox(height: gap),
              pctPanel,
              SizedBox(height: gap),
              calendar,
              SizedBox(height: gap),
              report,
            ],
    );
  }

  Future<void> _pickStatus(LocalDate d, AttendanceStatus? current) async {
    await showHudDialog<void>(
      context: context,
      title: '${S.attendMonth.split(' // ').first} // ${d.key}',
      body: Builder(
        builder: (ctx) => Wrap(
          spacing: Sp.s2,
          runSpacing: Sp.s2,
          children: [
            for (final s in AttendanceStatus.values)
              _StatusButton(
                status: s,
                selected: s == current,
                onTap: () {
                  _set(d, s);
                  Navigator.of(ctx).pop();
                },
              ),
            if (current != null)
              HudButton.secondary(
                label: S.clearDay,
                onPressed: () {
                  _set(d, null);
                  Navigator.of(ctx).pop();
                },
              ),
          ],
        ),
      ),
      actions: [
        Builder(
          builder: (ctx) => HudButton.secondary(
            label: S.cancel,
            onPressed: () => Navigator.of(ctx).pop(),
          ),
        ),
      ],
    );
  }
}

class _TodayPanel extends StatelessWidget {
  const _TodayPanel({
    required this.today,
    required this.status,
    required this.isOffDay,
    required this.onSet,
  });
  final LocalDate today;
  final AttendanceStatus? status;
  final bool isOffDay;
  final ValueChanged<AttendanceStatus> onSet;

  @override
  Widget build(BuildContext context) {
    final t = HudType.of(context);
    return HudPanel(
      title: S.attendToday,
      lamp: status == null ? LampState.idle : LampState.live,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HudText(
            '${weekdayNames[today.weekday - 1]} ${today.key}'
            '${isOffDay ? '  //  ${S.todayIsOff}' : ''}',
            style: t.caption,
          ),
          const SizedBox(height: Sp.s3),
          LayoutBuilder(
            builder: (context, box) {
              final cols = box.maxWidth < 420 ? 2 : 4;
              final w = (box.maxWidth - Sp.s2 * (cols - 1)) / cols;
              return Wrap(
                spacing: Sp.s2,
                runSpacing: Sp.s2,
                children: [
                  for (final s in AttendanceStatus.values)
                    SizedBox(
                      width: w,
                      child: _StatusButton(
                        status: s,
                        selected: s == status,
                        big: true,
                        onTap: () => onSet(s),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _StatusButton extends StatelessWidget {
  const _StatusButton({
    required this.status,
    required this.selected,
    required this.onTap,
    this.big = false,
  });
  final AttendanceStatus status;
  final bool selected, big;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final col = statusColor(c, status);
    return Interactive(
      onTap: onTap,
      semanticLabel: statusLabel(status),
      toggled: selected,
      builder: (context, s) => AnimatedScale(
        scale: s.pressed ? 0.97 : 1,
        duration: Motion.micro,
        child: CustomPaint(
          painter: ChamferFramePainter(
            fill: selected
                ? col
                : (s.hovered
                      ? col.withValues(alpha: 0.12)
                      : c.bg.withValues(alpha: 0)),
            frame: col,
            frameWidth: selected ? Stroke.heavy : Stroke.normal,
            cut: Chamfer.s,
            corners: Corners.signature,
            glow: selected
                ? effectiveGlow(context, GlowLevel.g2)
                : GlowLevel.none,
          ),
          child: SizedBox(
            height: big ? 56 : 44,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Sp.s3),
              child: Center(
                widthFactor: 1,
                child: HudText(
                  statusLabel(status),
                  style: t.label,
                  color: selected ? c.onFill : col,
                  glow: GlowLevel.none,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PercentPanel extends StatelessWidget {
  const _PercentPanel({required this.summary, required this.targetPercent});
  final AttendanceSummary summary;
  final int targetPercent;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final pct = summary.percent;
    final low = summary.belowTarget;
    final col = low ? c.alarm : c.live;
    final String projection;
    if (pct == null) {
      projection = S.noAttendance;
    } else if (low) {
      final n = summary.needInARow;
      projection = n == null ? S.targetUnreachable : S.needInARow(n);
    } else {
      projection = S.canMiss(summary.canMiss);
    }
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TickUp(
          value: pct ?? 0,
          builder: (v) => HudText(
            pct == null ? '--.-%' : '${v.toStringAsFixed(1)}%',
            style: t.display,
            color: pct == null ? c.dim : col,
          ),
        ),
        HudText(S.formula, style: t.caption),
        const SizedBox(height: Sp.s3),
        SegmentedBar(
          value: (pct ?? 0) / 100,
          alarm: low,
          marker: targetPercent / 100,
        ),
        const SizedBox(height: Sp.s2),
        Wrap(
          spacing: Sp.s4,
          runSpacing: Sp.s1,
          children: [
            HudText(S.target(targetPercent), style: t.label, color: c.title),
            HudText(
              projection,
              style: t.label,
              color: low ? c.alarm : c.primary,
            ),
          ],
        ),
        const SizedBox(height: Sp.s1),
        HudText(
          S.countsLine(
            summary.present,
            summary.absent,
            summary.excused,
            summary.holiday,
          ),
          style: t.caption,
        ),
      ],
    );
    return low
        ? HudPanel.alarm(title: S.attendOverall, child: content)
        : HudPanel(
            title: S.attendOverall,
            lamp: pct == null ? LampState.idle : LampState.live,
            staggerIndex: 1,
            child: content,
          );
  }
}

class _MonthPanel extends StatelessWidget {
  const _MonthPanel({
    required this.month,
    required this.today,
    required this.byDate,
    required this.offDays,
    required this.weekStart,
    required this.onMonth,
    required this.onDay,
  });
  final LocalDate month, today;
  final Map<LocalDate, AttendanceStatus> byDate;
  final Set<int> offDays;
  final int weekStart;
  final ValueChanged<LocalDate> onMonth, onDay;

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
    final first = month.startOfWeek(weekStart);
    final rows = ((month.daysInMonth + month.daysSince(first)) / 7).ceil();
    final prev = month.addDays(-1).startOfMonth;
    final next = month.addDays(month.daysInMonth).startOfMonth;
    return HudPanel(
      title: S.attendMonth,
      staggerIndex: 2,
      action: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Nav(
            icon: HudIconData.chevronLeft,
            label: 'PREV',
            onTap: () => onMonth(prev),
          ),
          HudText('${_months[month.month - 1]} ${month.year}', style: t.label),
          _Nav(
            icon: HudIconData.chevronRight,
            label: 'NEXT',
            onTap: () => onMonth(next),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Center(
                    child: HudText(
                      weekdayNames[(weekStart - 1 + i) % 7].substring(0, 2),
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
                    child: _dayCell(context, c, t, first.addDays(r * 7 + i)),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _dayCell(BuildContext context, HudColors c, HudType t, LocalDate d) {
    final inMonth = d.month == month.month;
    if (!inMonth) return const SizedBox(height: 40);
    final s = byDate[d];
    final future = d.isAfter(today);
    final off = offDays.contains(d.weekday);
    final col = s == null ? null : statusColor(c, s);
    final cell = Container(
      height: 40,
      margin: const EdgeInsets.all(2),
      child: CustomPaint(
        painter: _CellPainter(
          fill: col?.withValues(alpha: 0.85),
          frame: d == today
              ? c.title
              : (col ?? c.dim.withValues(alpha: future ? 0.25 : 0.5)),
          hatch: off && s == null ? c.dim.withValues(alpha: 0.5) : null,
          today: d == today,
        ),
        child: Center(
          child: HudText(
            '${d.day}',
            style: t.caption,
            color: col != null ? c.onFill : (future ? c.dim : c.primary),
          ),
        ),
      ),
    );
    if (future) return cell;
    return Interactive(
      onTap: () => onDay(d),
      semanticLabel: '${d.key} ${s == null ? '' : statusLabel(s)}',
      corners: Corners.topLeftOnly,
      builder: (_, _) => cell,
    );
  }
}

class _CellPainter extends CustomPainter {
  _CellPainter({
    this.fill,
    required this.frame,
    this.hatch,
    required this.today,
  });
  final Color? fill;
  final Color frame;
  final Color? hatch;
  final bool today;

  @override
  void paint(Canvas canvas, Size size) {
    final path = chamferPath(Offset.zero & size, 5, Corners.topLeftOnly);
    if (fill != null) canvas.drawPath(path, Paint()..color = fill!);
    if (hatch != null) {
      canvas.save();
      canvas.clipPath(path);
      final p = Paint()
        ..color = hatch!
        ..strokeWidth = Stroke.hairline;
      for (double x = -size.height; x < size.width; x += 6) {
        canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), p);
      }
      canvas.restore();
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = today ? Stroke.heavy : Stroke.hairline
        ..color = frame,
    );
  }

  @override
  bool shouldRepaint(_CellPainter o) =>
      o.fill != fill ||
      o.frame != frame ||
      o.hatch != hatch ||
      o.today != today;
}

class _Nav extends StatelessWidget {
  const _Nav({required this.icon, required this.label, required this.onTap});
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
        dimension: HudTheme.of(context).compact ? 44 : 32,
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

/// Weekly bars and monthly list (scope-style charts arrive in Stage 7).
class _ReportPanel extends StatelessWidget {
  const _ReportPanel({
    required this.days,
    required this.target,
    required this.offDays,
    required this.weekStart,
  });
  final List<AttendanceDay> days;
  final double target;
  final Set<int> offDays;
  final int weekStart;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final weeks = weeklyReport(
      days,
      target: target,
      offDays: offDays,
      weekStart: weekStart,
    ).where((b) => b.summary.percent != null).toList();
    final recent = weeks.length > 8 ? weeks.sublist(weeks.length - 8) : weeks;
    final months = monthlyReport(
      days,
      target: target,
      offDays: offDays,
    ).where((b) => b.summary.percent != null).toList().reversed.take(6);

    Widget row(String label, AttendanceSummary s) {
      final low = s.belowTarget;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            SizedBox(width: 96, child: HudText(label, style: t.caption)),
            Expanded(
              child: SegmentedBar(
                value: s.percent! / 100,
                alarm: low,
                marker: target,
              ),
            ),
            const SizedBox(width: Sp.s2),
            SizedBox(
              width: 64,
              child: HudText(
                '${s.percent!.toStringAsFixed(1)}%',
                style: t.label,
                color: low ? c.alarm : c.primary,
                textAlign: TextAlign.right,
              ),
            ),
          ],
        ),
      );
    }

    return HudPanel(
      title: S.attendReport,
      staggerIndex: 3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HudText(S.weekly, style: t.label, color: c.title),
          if (recent.isEmpty) HudText(S.noAttendance, style: t.caption),
          for (final b in recent) row(b.start.key.substring(5), b.summary),
          const SizedBox(height: Sp.s3),
          HudText(S.monthly, style: t.label, color: c.title),
          if (months.isEmpty) HudText(S.noAttendance, style: t.caption),
          for (final b in months) row(b.start.key.substring(0, 7), b.summary),
        ],
      ),
    );
  }
}
