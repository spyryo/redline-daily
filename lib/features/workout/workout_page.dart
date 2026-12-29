import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../audio/sound_service.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/metrics.dart';
import '../../domain/timer_engine.dart' show clockText;
import '../../domain/workout.dart';
import '../../l10n/strings.dart';
import '../../platform/native_bridge.dart';
import '../../theme/crt_settings.dart';
import '../../theme/glow.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_dialog.dart';
import '../../widgets/hud_icons.dart';
import '../../widgets/interactive.dart';
import '../body/body_providers.dart';
import '../body/check_in.dart';
import 'workout_controller.dart';

/// Zone colours, cool to hot. Picked to read on the dark workout screen.
const zoneColors = [
  Color(0xFF8FA3B5),
  Color(0xFF6FB7FF),
  Color(0xFF4FD8C4),
  Color(0xFF8BE36B),
  Color(0xFFFFC94A),
  Color(0xFFFF8C42),
  Color(0xFFFF5D6C),
];

const _bg = Color(0xFF06121F);
const _ink = Color(0xFFF2F8FF);
const _soft = Color(0xFFA9BFD3);

/// The whole workout at a glance: a bar per step, as wide as it is long and
/// as tall as it is hard.
class WorkoutProfile extends StatelessWidget {
  const WorkoutProfile({
    super.key,
    required this.steps,
    this.height = 56,
    this.positionMs,
  });
  final List<WorkoutStep> steps;
  final double height;

  /// Rides so far; what is behind is dimmed.
  final int? positionMs;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(double.infinity, height),
    painter: _ProfilePainter(steps, positionMs),
  );
}

class _ProfilePainter extends CustomPainter {
  _ProfilePainter(this.steps, this.at);
  final List<WorkoutStep> steps;
  final int? at;

  @override
  void paint(Canvas canvas, Size size) {
    final total = steps.fold(0, (a, s) => a + s.seconds);
    if (total == 0) return;
    var x = 0.0;
    var ms = 0;
    for (final s in steps) {
      final w = size.width * s.seconds / total;
      final h = size.height * (s.zone + 1.5) / 7.5;
      final end = ms + s.seconds * 1000;
      final past = at != null && at! >= end;
      final gap = w > 4 ? 1.0 : 0.0;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, size.height - h, w - gap, h),
          Radius.circular(w > 8 ? 3 : 0),
        ),
        Paint()..color = zoneColors[s.zone].withValues(alpha: past ? 0.3 : 1),
      );
      x += w;
      ms = end;
    }
    if (at != null) {
      final px = size.width * at! / (total * 1000);
      canvas.drawRect(
        Rect.fromLTWH(px.clamp(0, size.width - 2), 0, 2, size.height),
        Paint()..color = _ink,
      );
    }
  }

  @override
  bool shouldRepaint(_ProfilePainter o) => o.steps != steps || o.at != at;
}

/// Opens the guided workout of [task], starting it unless it is already on.
Future<void> openWorkout(
  BuildContext context,
  WidgetRef ref,
  PlannerTask task,
) async {
  ref.read(workoutProvider.notifier).begin(task);
  await showWorkout(context);
}

/// Shows the workout under way over everything else.
Future<void> showWorkout(BuildContext context) {
  final theme = HudTheme.of(context);
  final fx = HudEffects.of(context);
  return Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      transitionDuration: Motion.normal,
      reverseTransitionDuration: Motion.normal,
      transitionsBuilder: (_, a, _, child) =>
          FadeTransition(opacity: a, child: child),
      pageBuilder: (_, _, _) => HudTheme(
        colors: theme.colors,
        compact: theme.compact,
        cleanFont: theme.cleanFont,
        child: HudEffects(
          crt: fx.crt,
          reducedMotion: fx.reducedMotion,
          child: const WorkoutPage(),
        ),
      ),
    ),
  );
}

/// One step at a time, big enough to read from a bike: what to do, how long
/// is left, how it should feel and what comes next.
class WorkoutPage extends ConsumerStatefulWidget {
  const WorkoutPage({super.key});
  @override
  ConsumerState<WorkoutPage> createState() => _WorkoutPageState();
}

class _WorkoutPageState extends ConsumerState<WorkoutPage> {
  late final Timer _tick;
  int? _step, _second;
  bool _awake = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 200), (_) => _onTick());
    WidgetsBinding.instance.addPostFrameCallback((_) => _onTick());
  }

  @override
  void dispose() {
    _tick.cancel();
    if (_awake) NativeBridge.keepAwake(false);
    super.dispose();
  }

  int get _now => ref.read(clockProvider).nowUtcMs();

  /// Beeps for the last three seconds and at every change, then redraws.
  void _onTick() {
    if (!mounted) return;
    final run = ref.read(workoutProvider);
    if (run == null) return;
    final awake = run.running && !run.finished(_now);
    if (awake != _awake) {
      _awake = awake;
      NativeBridge.keepAwake(awake);
    }
    final (i, left) = run.at(_now);
    final sec = (left / 1000).ceil();
    if (run.finished(_now)) {
      if (run.running) {
        ref.read(workoutProvider.notifier).pause();
        ref.read(soundServiceProvider).play(Sfx.timerEnd);
        HapticFeedback.heavyImpact();
      }
    } else if (run.running) {
      final sound = ref.read(soundServiceProvider);
      if (_step != null && _step != i) {
        sound.play(Sfx.phaseChange);
        HapticFeedback.heavyImpact();
      } else if (sec != _second && sec <= 3 && _second != null) {
        sound.play(Sfx.countInc, rate: 1 + (3 - sec) * 0.15);
      }
    }
    if (sec != _second || i != _step) {
      setState(() {
        _second = sec;
        _step = i;
      });
    }
  }

  void _act(void Function(WorkoutController c) f) {
    ref.read(soundServiceProvider).play(Sfx.uiClick);
    f(ref.read(workoutProvider.notifier));
    // The jump is the user's own; no "step changed" sound on top.
    _step = null;
    _second = null;
    _onTick();
  }

  Future<void> _end() async {
    final ctl = ref.read(workoutProvider.notifier)..pause();
    setState(() {});
    final t = HudType.of(context);
    Widget b(String label, String v, {bool main = false}) => Builder(
      builder: (ctx) => main
          ? HudButton(label: label, onPressed: () => Navigator.of(ctx).pop(v))
          : HudButton.secondary(
              label: label,
              onPressed: () => Navigator.of(ctx).pop(v),
            ),
    );
    final r = await showHudDialog<String>(
      context: context,
      title: S.endWorkoutTitle,
      body: HudText(S.endWorkoutBody, style: t.body, upper: false),
      actions: [
        b(S.discardWorkout, 'drop'),
        b(S.finishWorkout, 'finish'),
        b(S.keepRiding, 'go', main: true),
      ],
    );
    if (!mounted) return;
    switch (r) {
      case 'drop':
        _leave(ctl.discard);
      case 'finish':
        setState(() => _early = true);
      default:
        ctl.toggle();
    }
  }

  bool _early = false;

  /// Closes the page first, so it never draws an empty workout.
  void _leave(void Function() then) {
    Navigator.of(context).pop();
    then();
  }

  Future<void> _save(int? effort) async {
    final overlay = Overlay.of(context, rootOverlay: true).context;
    final ctl = ref.read(workoutProvider.notifier);
    ref.read(soundServiceProvider).play(Sfx.taskComplete);
    _leave(() {});
    await ctl.finish(effort: effort);
    if (overlay.mounted) showHudToast(overlay, S.workoutDone);
  }

  @override
  Widget build(BuildContext context) {
    final run = ref.watch(workoutProvider);
    if (run == null) return const ColoredBox(color: _bg);
    final done = _early || run.finished(_now);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !done) _end();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.space): () =>
              _act((c) => c.toggle()),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
              _act((c) => c.skip()),
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
              _act((c) => c.back()),
          const SingleActivator(LogicalKeyboardKey.escape): _end,
        },
        child: Focus(
          autofocus: true,
          child: ColoredBox(
            color: _bg,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(Sp.s4),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: done ? _finished(run) : _riding(run),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _riding(WorkoutRun run) {
    final t = HudType.of(context);
    final (i, left) = run.at(_now);
    final s = run.steps[i];
    final next = i + 1 < run.steps.length ? run.steps[i + 1] : null;
    final col = zoneColors[s.zone];
    final hr = ref.watch(latestMetricProvider(Metric.thresholdHr))?.value;
    final bpm = hr == null ? null : zoneBpm(s.zone, hr);
    String len(WorkoutStep s) => clockText(s.seconds * 1000);
    Widget facts(String label, String value) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        HudText(label, style: t.caption, color: _soft),
        const SizedBox(height: 2),
        HudText(value, style: t.h2, color: _ink, glow: GlowLevel.none),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: HudText(
                run.title,
                style: t.label,
                color: _soft,
                upper: false,
                maxLines: 2,
              ),
            ),
            const SizedBox(width: Sp.s3),
            _Plain(label: S.endWorkout, onTap: _end),
          ],
        ),
        const SizedBox(height: Sp.s3),
        WorkoutProfile(
          steps: run.steps,
          height: 48,
          positionMs: run.positionMs(_now),
        ),
        const SizedBox(height: Sp.s2),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            HudText(
              '${i + 1}/${run.steps.length}',
              style: t.caption,
              color: _soft,
            ),
            HudText(
              '${clockText(run.totalMs - run.positionMs(_now))} ${S.workoutLeft}',
              style: t.caption,
              color: _soft,
            ),
          ],
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (_, box) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    HudText(
                      s.zone == 0
                          ? zoneNames[0]
                          : 'Z${s.zone} ${zoneNames[s.zone]}',
                      style: t.h1,
                      color: col,
                      textAlign: TextAlign.center,
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: HudText(
                        clockText(left),
                        style: HudTextStyle(
                          t.numberBig.style.copyWith(
                            fontSize: (box.maxHeight * 0.3).clamp(64, 150),
                            height: 1.2,
                          ),
                          GlowLevel.none,
                        ),
                        color: run.running ? _ink : _soft,
                      ),
                    ),
                    if (s.cue.isNotEmpty) ...[
                      const SizedBox(height: Sp.s2),
                      HudText(
                        s.cue,
                        style: t.body,
                        color: _ink,
                        upper: false,
                        textAlign: TextAlign.center,
                      ),
                    ],
                    if (s.zone > 0) ...[
                      const SizedBox(height: Sp.s4),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: Sp.s6,
                        runSpacing: Sp.s3,
                        children: [
                          if (s.rpm.isNotEmpty) facts('RPM', s.rpm),
                          if (bpm != null)
                            facts(
                              'BPM',
                              bpm.$1 == null
                                  ? '< ${bpm.$2}'
                                  : '${bpm.$1}-${bpm.$2}',
                            ),
                          facts('FEELS LIKE', zoneTalk[s.zone]),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        HudText(
          next == null
              ? S.workoutLast
              : '${S.workoutNext}: ${len(next)} '
                    '${next.zone == 0 ? zoneNames[0] : 'Z${next.zone} ${zoneNames[next.zone]}'}',
          style: t.label,
          color: next == null ? _soft : zoneColors[next.zone],
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: Sp.s4),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _Round(
              icon: HudIconData.chevronLeft,
              label: S.stepBack,
              onTap: () => _act((c) => c.back()),
            ),
            const SizedBox(width: Sp.s5),
            _Round(
              icon: run.running ? HudIconData.pause : HudIconData.play,
              label: run.running ? S.pause : S.resume,
              size: 84,
              fill: col,
              onTap: () => _act((c) => c.toggle()),
            ),
            const SizedBox(width: Sp.s5),
            _Round(
              icon: HudIconData.chevronRight,
              label: S.nextStep,
              onTap: () => _act((c) => c.skip()),
            ),
          ],
        ),
      ],
    );
  }

  int? _effort;

  Widget _finished(WorkoutRun run) {
    final t = HudType.of(context);
    return SingleChildScrollView(
      child: Column(
        children: [
          HudText(
            S.workoutDone,
            style: t.h1,
            color: zoneColors[3],
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: Sp.s2),
          HudText(
            '${(run.riddenMs(_now) / 60000).round()} MIN',
            style: t.numberBig,
            color: _ink,
          ),
          const SizedBox(height: Sp.s5),
          HudText(S.howHard, style: t.h2, color: _ink),
          const SizedBox(height: Sp.s1),
          HudText(S.howHardHint, style: t.caption, color: _soft),
          const SizedBox(height: Sp.s3),
          SizedBox(
            width: 330,
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: Sp.s2,
              runSpacing: Sp.s2,
              children: [
                for (var i = 1; i <= 10; i++)
                  _Round(
                    text: '$i',
                    label: '$i',
                    size: 56,
                    fill: _effort == i ? zoneColors[1 + (i - 1) ~/ 2] : null,
                    onTap: () => setState(() => _effort = i),
                  ),
              ],
            ),
          ),
          const SizedBox(height: Sp.s5),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Sp.s4,
            runSpacing: Sp.s3,
            children: [
              _Plain(
                label: S.moreNumbers,
                onTap: () => openCheckIn(context, more: true),
              ),
              HudButton(label: S.saveWorkout, onPressed: () => _save(_effort)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Plain extends StatelessWidget {
  const _Plain({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Interactive(
    onTap: onTap,
    semanticLabel: label,
    builder: (context, s) => Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: Sp.s4, vertical: Sp.s2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: s.hovered ? _ink : _soft),
      ),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: HudText(label, style: HudType.of(context).label, color: _ink),
      ),
    ),
  );
}

class _Round extends StatelessWidget {
  const _Round({
    this.icon,
    this.text,
    required this.label,
    required this.onTap,
    this.size = 60,
    this.fill,
  });
  final HudIconData? icon;
  final String? text;
  final String label;
  final VoidCallback onTap;
  final double size;
  final Color? fill;

  @override
  Widget build(BuildContext context) => Interactive(
    onTap: onTap,
    semanticLabel: label,
    builder: (context, s) => AnimatedContainer(
      duration: Motion.fast,
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: fill ?? _ink.withValues(alpha: s.pressed ? 0.2 : 0.06),
        border: Border.all(
          color: fill ?? (s.hovered ? _ink : _soft.withValues(alpha: 0.5)),
          width: 2,
        ),
      ),
      child: text != null
          ? HudText(
              text!,
              style: HudType.of(context).h2,
              color: fill == null ? _ink : _bg,
              glow: GlowLevel.none,
            )
          : HudIcon(icon!, size: size * 0.4, color: fill == null ? _ink : _bg),
    ),
  );
}
