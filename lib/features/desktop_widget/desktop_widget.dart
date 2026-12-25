import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/settings.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/repositories.dart';
import '../../domain/habit_logic.dart';
import '../../domain/progression.dart';
import '../../domain/report.dart' show hoursText;
import '../../domain/timer_engine.dart';
import '../../effects/rank_slam.dart' show rankColor;
import '../../l10n/strings.dart';
import '../../theme/glow.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_icons.dart';
import '../../widgets/interactive.dart';
import '../../widgets/smooth_charts.dart';
import '../habits/habit_actions.dart';
import '../habits/habit_providers.dart';
import '../stats/stats_providers.dart';
import '../timer/label_sheet.dart';
import '../timer/timer_controller.dart';

/// Moves the app window in and out of widget size. A fake in tests.
abstract interface class WidgetWindow {
  Future<void> shrink();
  Future<void> restore();
  Future<void> drag();
}

/// Null where there is no window to shrink (phone, web).
final widgetWindowProvider = Provider<WidgetWindow?>((ref) => null);

const _kPosKey = 'local.widget.pos';
const kWidgetWindowSize = Size(330, 500);

/// Talks to windows/runner/flutter_window.cpp.
class NativeWidgetWindow implements WidgetWindow {
  NativeWidgetWindow(this._settings);
  final SettingsRepository _settings;
  static const _ch = MethodChannel('redline/window');

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  @override
  Future<void> shrink() async {
    // Back to where it stood last time (screen pixels).
    final at = (await _settings.get(
      _kPosKey,
    ))?.split(',').map(int.tryParse).nonNulls.toList();
    await _ch.invokeMethod<void>('shrink', {
      'width': kWidgetWindowSize.width.round(),
      'height': kWidgetWindowSize.height.round(),
      if (at?.length == 2) ...{'x': at![0], 'y': at[1]},
    });
  }

  @override
  Future<void> restore() async {
    final p = await _ch.invokeMapMethod<String, int>('restore');
    if (p != null) await _settings.set(_kPosKey, '${p['x']},${p['y']}');
  }

  @override
  Future<void> drag() => _ch.invokeMethod('drag');
}

/// Turns the window into the desktop widget until the user expands it.
Future<void> openDesktopWidget(BuildContext context, WidgetRef ref) async {
  final window = ref.read(widgetWindowProvider);
  if (window == null) return;
  final nav = Navigator.of(context, rootNavigator: true);
  final theme = HudTheme.of(context);
  await window.shrink();
  if (!nav.mounted) return;
  await nav.push<void>(
    PageRouteBuilder<void>(
      transitionDuration: Motion.fast,
      reverseTransitionDuration: Motion.fast,
      pageBuilder: (_, a, _) => FadeTransition(
        opacity: a,
        child: HudTheme(
          colors: theme.colors,
          compact: true,
          cleanFont: theme.cleanFont,
          child: const DesktopWidgetView(),
        ),
      ),
    ),
  );
  await window.restore();
}

/// Rank, today's habits and the timer in one small always-on-top window.
class DesktopWidgetView extends ConsumerStatefulWidget {
  const DesktopWidgetView({super.key});
  @override
  ConsumerState<DesktopWidgetView> createState() => _DesktopWidgetViewState();
}

class _DesktopWidgetViewState extends ConsumerState<DesktopWidgetView> {
  Timer? _tick;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _exit() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final today = ref.watch(todayProvider).value;
    final score = ref.watch(styleScoreProvider);
    final lvl = ref.watch(levelProvider);
    final views = ref.watch(habitViewsProvider).value ?? const <HabitView>[];
    final due = views.where((v) => v.dueToday).toList()
      ..sort((a, b) => (a.doneToday ? 1 : 0) - (b.doneToday ? 1 : 0));
    final done = due.where((v) => v.doneToday).length;
    final s = ref.watch(timerControllerProvider);
    final cfg = pomodoroOf(AppSettingsScope.of(context));
    if (s.running) {
      _tick ??= Timer.periodic(
        const Duration(milliseconds: 500),
        (_) => mounted ? setState(() {}) : null,
      );
    } else {
      _tick?.cancel();
      _tick = null;
    }
    final now = ref.watch(clockProvider).nowUtcMs();
    final per = ref.watch(focusPerDayProvider);
    var week = 0;
    if (today != null) {
      final w0 = today.startOfWeek(ref.watch(weekStartProvider));
      for (var i = 0; i < 7; i++) {
        week += per[w0.addDays(i)] ?? 0;
      }
    }
    final rank = score == null ? c.primary : rankColor(c, score.rank);

    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _exit},
      child: Focus(
        autofocus: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            // Azure: the sky photo behind every screen shows through.
            color: c.glass ? c.surface : c.chrome.withValues(alpha: 1),
            border: Border.all(color: c.primary.withValues(alpha: 0.5)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Title strip: drag it anywhere.
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanStart: (_) => ref.read(widgetWindowProvider)?.drag(),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          Sp.s4,
                          Sp.s3,
                          Sp.s2,
                          Sp.s2,
                        ),
                        child: Row(
                          children: [
                            HudText(
                              score?.rank.label ?? '-',
                              style: t.h1,
                              color: rank,
                            ),
                            const SizedBox(width: Sp.s3),
                            HudText(S.level(lvl.level), style: t.label),
                          ],
                        ),
                      ),
                    ),
                  ),
                  HudIconButton(
                    icon: HudIcon(
                      HudIconData.expand,
                      size: 18,
                      color: c.primary,
                    ),
                    semanticLabel: S.widgetExit,
                    onPressed: _exit,
                  ),
                  const SizedBox(width: Sp.s2),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Sp.s4),
                child: SmoothBar(value: lvl.progress, color: c.live, height: 6),
              ),
              if (score != null && today != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(Sp.s4, Sp.s2, Sp.s4, 0),
                  child: HudText(
                    rankRemark(score.rank, today),
                    style: t.caption,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Sp.s4, Sp.s4, Sp.s4, Sp.s1),
                child: Row(
                  children: [
                    Expanded(child: HudText(S.dashToday, style: t.label)),
                    HudText(
                      '$done/${due.length}',
                      style: t.label,
                      color: due.isNotEmpty && done == due.length
                          ? c.live
                          : null,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: due.isEmpty
                    ? Center(child: HudText(S.noneDue, style: t.caption))
                    : ListView(
                        padding: const EdgeInsets.symmetric(horizontal: Sp.s4),
                        children: [
                          for (final v in due)
                            _TickRow(key: ValueKey(v.id), view: v),
                        ],
                      ),
              ),
              Container(
                padding: const EdgeInsets.all(Sp.s4),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(color: c.primary.withValues(alpha: 0.35)),
                  ),
                ),
                child: Column(
                  children: [
                    HudText(
                      s.isIdle
                          ? '${S.thisWeek} ${hoursText(week)}'
                          : phaseLabel(s, cfg),
                      style: t.caption,
                    ),
                    const SizedBox(height: Sp.s1),
                    HudText(
                      s.mode == TimerMode.pomodoro
                          ? clockText(s.remainingMs(now, cfg))
                          : stopwatchText(s.elapsedMs(now)),
                      style: t.numberBig,
                      color: s.running ? c.live : c.primary,
                    ),
                    const SizedBox(height: Sp.s3),
                    HudButton(
                      label: s.running
                          ? S.pause
                          : (s.isIdle ? S.startFocusLong : S.resume),
                      onPressed: () => startFocusFlow(context, ref),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One tap ticks the habit; counted habits jump to their goal.
class _TickRow extends ConsumerWidget {
  const _TickRow({super.key, required this.view});
  final HabitView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final v = view, done = view.doneToday;
    final h = v.habit;
    return Interactive(
      onTap: done && h.goalType != GoalType.check
          ? null
          : () => setHabitValue(
              context,
              ref,
              h,
              v.today,
              done ? 0 : goalValue(h.goalType, h.goalTarget),
              wasDone: done,
              today: v.today,
            ),
      semanticLabel: '${h.name}, ${done ? 'DONE' : 'NOT DONE'}',
      builder: (context, s) => Padding(
        padding: const EdgeInsets.symmetric(vertical: Sp.s2),
        child: Row(
          children: [
            AnimatedContainer(
              duration: Motion.fast,
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: done ? c.live : c.bg.withValues(alpha: 0),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: done || s.hovered ? c.live : c.primary,
                  width: 2,
                ),
              ),
              child: done
                  ? HudIcon(HudIconData.check, size: 14, color: c.onFill)
                  : null,
            ),
            const SizedBox(width: Sp.s3),
            Expanded(
              child: HudText(
                h.name,
                upper: false,
                style: t.body,
                color: done ? c.live : c.text,
                maxLines: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
