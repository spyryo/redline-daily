import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/settings.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/dates.dart';
import '../../domain/planner_logic.dart' show hhmm;
import '../../domain/timer_engine.dart';
import '../../effects/motion_widgets.dart';
import '../../effects/shake.dart';
import '../../l10n/strings.dart';
import '../../theme/chamfer.dart';
import '../../theme/crt_settings.dart';
import '../../theme/glow.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_dialog.dart';
import '../../widgets/hud_icons.dart';
import '../../widgets/hud_panel.dart';
import '../../widgets/interactive.dart';
import '../../widgets/paint_utils.dart';
import '../habits/habit_actions.dart' show accentColor, habitAccents;
import '../habits/habit_providers.dart' show todayProvider, weekStartProvider;
import '../habits/habit_row.dart' show MiniStepper;
import '../planner/planner_providers.dart' show subjectsProvider;
import 'countdown_view.dart';
import 'timer_controller.dart';
import 'timer_widgets.dart';

enum TimerTab { pomodoro, stopwatch, countdown }

enum LogRange { day, week, month }

/// 05 TIMER (spec 16.6). Built to be obvious at a glance: one big action
/// button, a large ring, subjects as tap-once chips and a plain "today"
/// summary.
class TimerScreen extends ConsumerStatefulWidget {
  const TimerScreen({super.key});

  @override
  ConsumerState<TimerScreen> createState() => _TimerScreenState();
}

class _TimerScreenState extends ConsumerState<TimerScreen> {
  late TimerTab _tab =
      ref.read(timerControllerProvider).mode == TimerMode.stopwatch
      ? TimerTab.stopwatch
      : TimerTab.pomodoro;
  StreamSubscription<TimerEvent>? _events;
  bool _flash = false;
  int _celebrateCount = 0;
  String? _celebrateLabel;
  bool _celebrateInfo = false;

  @override
  void initState() {
    super.initState();
    _events = ref
        .read(timerControllerProvider.notifier)
        .events
        .listen(_onEvent);
  }

  @override
  void dispose() {
    _events?.cancel();
    super.dispose();
  }

  void _onEvent(TimerEvent e) {
    if (!mounted) return;
    switch (e) {
      case TimerEvent.focusDone:
        setState(() {
          _flash = true;
          _celebrateCount++;
          _celebrateLabel = S.focusComplete;
          _celebrateInfo = false;
        });
        Shaker.handle(context)();
        showHudToast(context, S.focusComplete);
        Future<void>.delayed(const Duration(milliseconds: 650), () {
          if (mounted) setState(() => _flash = false);
        });
      case TimerEvent.breakDone:
        setState(() {
          _celebrateCount++;
          _celebrateLabel = S.breakOver;
          _celebrateInfo = true;
        });
        showHudToast(context, S.breakOver);
      case TimerEvent.sessionSaved:
        setState(() {
          _celebrateCount++;
          _celebrateLabel = S.sessionSaved;
          _celebrateInfo = false;
        });
        showHudToast(context, S.sessionSaved);
    }
  }

  bool _textFocused() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    return ctx != null &&
        ctx.findAncestorStateOfType<EditableTextState>() != null;
  }

  Future<void> _setTab(TimerTab tab) async {
    if (tab == _tab) return;
    final ctl = ref.read(timerControllerProvider.notifier);
    final s = ref.read(timerControllerProvider);
    if (tab != TimerTab.countdown) {
      final mode = tab == TimerTab.stopwatch
          ? TimerMode.stopwatch
          : TimerMode.pomodoro;
      if (mode != s.mode && !s.isIdle) {
        final ok = await _confirmSwitch();
        if (!ok) return;
      }
      ctl.setMode(mode);
    }
    setState(() => _tab = tab);
  }

  Future<bool> _confirmSwitch() async {
    final t = HudType.of(context);
    final r = await showHudDialog<bool>(
      context: context,
      title: S.switchModeTitle,
      body: HudText(S.switchModeBody, style: t.body),
      actions: [
        Builder(
          builder: (ctx) => HudButton.secondary(
            label: S.cancel,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
        ),
        Builder(
          builder: (ctx) => HudButton.danger(
            label: S.switchMode,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ),
      ],
    );
    return r == true;
  }

  @override
  Widget build(BuildContext context) {
    final compact = HudTheme.of(context).compact;
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    final pad = compact ? Sp.s3 : Sp.s5;

    final tabs = HudSegmented<TimerTab>(
      options: const {
        TimerTab.pomodoro: S.modePomodoro,
        TimerTab.stopwatch: S.modeStopwatch,
        TimerTab.countdown: S.modeCountdown,
      },
      selected: _tab,
      onChanged: _setTab,
    );

    final Widget content;
    if (_tab == TimerTab.countdown) {
      content = const CountdownView();
    } else {
      final main = _TimerMain(
        flash: _flash,
        celebrateCount: _celebrateCount,
        celebrateLabel: _celebrateLabel,
        celebrateInfo: _celebrateInfo,
      );
      const side = _TodayPanel();
      content = wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: SingleChildScrollView(child: main)),
                const SizedBox(width: Sp.s4),
                const Expanded(
                  flex: 4,
                  child: SingleChildScrollView(child: side),
                ),
              ],
            )
          : ListView(
              key: const PageStorageKey('timer'),
              padding: const EdgeInsets.only(bottom: Sp.s6),
              children: [
                main,
                const SizedBox(height: Sp.s3),
                side,
              ],
            );
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): () {
          if (_tab != TimerTab.countdown && !_textFocused()) {
            final s = ref.read(timerControllerProvider);
            if (s.subjectId != null || s.running) {
              ref.read(timerControllerProvider.notifier).toggle();
            }
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: Padding(
          padding: EdgeInsets.fromLTRB(pad, pad, pad, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(child: tabs),
              ),
              const SizedBox(height: Sp.s3),
              Expanded(child: content),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ring, digits, the big button and subject chips.
class _TimerMain extends ConsumerStatefulWidget {
  const _TimerMain({
    required this.flash,
    required this.celebrateCount,
    this.celebrateLabel,
    this.celebrateInfo = false,
  });
  final bool flash;
  final int celebrateCount;
  final String? celebrateLabel;
  final bool celebrateInfo;

  @override
  ConsumerState<_TimerMain> createState() => _TimerMainState();
}

class _TimerMainState extends ConsumerState<_TimerMain>
    with SingleTickerProviderStateMixin {
  // Drives the smooth orbiting scanner, breathing glow, and digit flicker.
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  void _sync() {
    final running = ref.read(timerControllerProvider).running;
    if (running && !_anim.isAnimating) _anim.repeat();
    if (!running && _anim.isAnimating) _anim.stop();
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(timerControllerProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _sync();
    });
    final ctl = ref.read(timerControllerProvider.notifier);
    final settings = AppSettingsScope.of(context);
    final cfg = pomodoroOf(settings);
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final compact = HudTheme.of(context).compact;
    final reduced = HudEffects.of(context).reducedMotion;
    final clock = ref.watch(clockProvider);
    final subjects = ref.watch(subjectsProvider).value ?? const <Subject>[];
    if (subjects.isNotEmpty && s.subjectId == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ref.read(timerControllerProvider).subjectId == null) {
          ctl.selectSubject(subjects.first.id);
        }
      });
    }
    final isBreak = s.mode == TimerMode.pomodoro && s.phase != Phase.focus;
    final accent = isBreak ? c.info : c.live;
    final needsSubject =
        s.subjectId == null || !subjects.any((x) => x.id == s.subjectId);

    final ring = AnimatedBuilder(
      animation: _anim,
      builder: (context, _) {
        final now = clock.nowUtcMs();
        final ms = s.mode == TimerMode.pomodoro
            ? s.remainingMs(now, cfg)
            : s.elapsedMs(now);
        final text = s.mode == TimerMode.pomodoro
            ? clockText(ms)
            : stopwatchText(ms);
        // Tiny flicker on running digits (idle motion, spec 15.7).
        final flick = s.running && !reduced
            ? 0.92 + 0.08 * ((_anim.value * 7) % 1)
            : 1.0;
        return CelebrationBurst(
          triggerCount: widget.celebrateCount,
          color: widget.celebrateInfo ? c.info : c.live,
          label: widget.celebrateLabel,
          child: CompletionFlash(
            done: widget.flash,
            color: c.live,
            child: SegmentRing(
              size: compact ? 260 : 320,
              progress: s.progress(now, cfg),
              color: accent,
              off: c.dim.withValues(alpha: 0.45),
              flicker: s.running && !reduced ? (_anim.value * 12) % 1 : 1,
              running: s.running && !reduced,
              pulse: _anim.value,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  HudText(
                    phaseLabel(s, cfg),
                    style: t.label,
                    color: isBreak ? c.info : c.title,
                    glow: GlowLevel.g2,
                  ),
                  const SizedBox(height: Sp.s1),
                  Opacity(
                    opacity: flick,
                    child: Glow(
                      level: s.running ? GlowLevel.g3 : GlowLevel.g2,
                      child: Text(
                        text,
                        style: bigDigits(
                          t,
                          compact,
                        ).copyWith(color: s.running ? accent : c.primary),
                      ),
                    ),
                  ),
                  const SizedBox(height: Sp.s2),
                  if (s.mode == TimerMode.pomodoro)
                    RoundDots(
                      total: cfg.cyclesBeforeLong,
                      done: s.phase == Phase.focus ? s.cycle - 1 : s.cycle,
                      color: c.live,
                      off: c.dim,
                    )
                  else
                    HudText(S.laps(s.laps.length), style: t.caption),
                ],
              ),
            ),
          ),
        );
      },
    );

    final big = _BigButton(
      label: s.running ? S.pause : (s.isIdle ? S.start : S.resume),
      running: s.running,
      enabled: s.running || !needsSubject,
      onTap: ctl.toggle,
    );

    final secondary = Wrap(
      alignment: WrapAlignment.center,
      spacing: Sp.s3,
      runSpacing: Sp.s2,
      children: s.mode == TimerMode.pomodoro
          ? [
              HudButton.secondary(
                label: S.reset,
                onPressed: s.isIdle ? null : ctl.reset,
              ),
              HudButton.secondary(
                label: S.skip,
                onPressed: s.isIdle ? null : ctl.skip,
              ),
              HudButton.secondary(
                label: S.setup,
                onPressed: () => _openSetup(context),
              ),
            ]
          : [
              HudButton.secondary(
                label: S.lap,
                onPressed: s.running ? ctl.lap : null,
              ),
              HudButton(
                label: S.stopSave,
                onPressed: s.isIdle
                    ? null
                    : () async {
                        final overlay = Overlay.of(context).context;
                        final ok = await ctl.stopAndSave();
                        if (overlay.mounted) {
                          showHudToast(
                            overlay,
                            ok ? S.sessionSaved : S.sessionTooShort,
                            error: !ok,
                          );
                        }
                      },
              ),
              HudButton.secondary(
                label: S.reset,
                onPressed: s.isIdle ? null : ctl.reset,
              ),
            ],
    );

    return HudPanel.hero(
      title: s.mode == TimerMode.pomodoro ? S.modePomodoro : S.modeStopwatch,
      lamp: s.running ? LampState.live : LampState.idle,
      child: Column(
        children: [
          _SubjectChips(
            subjects: subjects,
            selected: s.subjectId,
            onSelect: ctl.selectSubject,
          ),
          if (needsSubject) ...[
            const SizedBox(height: Sp.s2),
            HudText(S.pickSubject, style: t.caption, color: c.primaryHot),
          ],
          const SizedBox(height: Sp.s4),
          ring,
          const SizedBox(height: Sp.s4),
          big,
          const SizedBox(height: Sp.s3),
          secondary,
          if (s.mode == TimerMode.pomodoro && s.isIdle) ...[
            const SizedBox(height: Sp.s3),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: Sp.s2,
              runSpacing: Sp.s2,
              children: [
                for (final m in const [15, 25, 45, 60])
                  HudChip(
                    label: '${m}M',
                    selected: settings.focusMin == m,
                    onTap: () => settings.focusMin = m,
                  ),
              ],
            ),
          ],
          if (s.mode == TimerMode.pomodoro && !s.isIdle) ...[
            const SizedBox(height: Sp.s2),
            HudText(S.resetHint, style: t.caption),
          ],
          if (s.mode == TimerMode.stopwatch && s.laps.isNotEmpty) ...[
            const SizedBox(height: Sp.s3),
            for (final (i, l) in s.laps.indexed.toList().reversed.take(5))
              HudText(
                '${S.lap} ${(i + 1).toString().padLeft(2, '0')}   ${stopwatchText(l)}',
                style: t.caption,
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _openSetup(BuildContext context) => showHudDialog<void>(
    context: context,
    title: S.timerSettings,
    body: const _PomodoroSetup(),
    actions: [
      Builder(
        builder: (ctx) =>
            HudButton(label: S.save, onPressed: () => Navigator.of(ctx).pop()),
      ),
    ],
  );
}

/// The one obvious action: wide, tall, orange (green while running).
class _BigButton extends StatelessWidget {
  const _BigButton({
    required this.label,
    required this.running,
    required this.enabled,
    required this.onTap,
  });
  final String label;
  final bool running, enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    return Interactive(
      onTap: enabled ? onTap : null,
      semanticLabel: label,
      builder: (context, s) {
        final base = !enabled ? c.dim : (running ? c.live : c.primaryHot);
        return AnimatedScale(
          scale: s.pressed ? 0.97 : 1,
          duration: Motion.micro,
          child: CustomPaint(
            painter: ChamferFramePainter(
              fill: running
                  ? base.withValues(alpha: s.hovered ? 0.22 : 0.14)
                  : base,
              frame: base,
              frameWidth: Stroke.heavy,
              cut: Chamfer.m,
              corners: Corners.signature,
              glow: enabled
                  ? effectiveGlow(
                      context,
                      s.hovered ? GlowLevel.g3 : GlowLevel.g2,
                    )
                  : GlowLevel.none,
            ),
            child: SizedBox(
              width: 260,
              height: 64,
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    HudIcon(
                      running ? HudIconData.stop : HudIconData.play,
                      color: running ? c.live : c.onFill,
                      size: 20,
                    ),
                    const SizedBox(width: Sp.s3),
                    HudText(
                      label,
                      style: t.h2,
                      color: running ? c.live : c.onFill,
                      glow: GlowLevel.none,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SubjectChips extends ConsumerWidget {
  const _SubjectChips({
    required this.subjects,
    required this.selected,
    required this.onSelect,
  });
  final List<Subject> subjects;
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: Sp.s2,
      runSpacing: Sp.s2,
      children: [
        for (final s in subjects)
          Interactive(
            onTap: () => onSelect(s.id),
            semanticLabel: s.name,
            toggled: s.id == selected,
            corners: Corners.topLeftOnly,
            builder: (context, st) {
              final col = accentColor(c, s.accent);
              final on = s.id == selected;
              return CustomPaint(
                painter: ChamferFramePainter(
                  fill: on
                      ? col
                      : (st.hovered
                            ? col.withValues(alpha: 0.15)
                            : c.bg.withValues(alpha: 0)),
                  frame: col,
                  frameWidth: on ? Stroke.heavy : Stroke.normal,
                  cut: Chamfer.s,
                  corners: Corners.topLeftOnly,
                  glow: on
                      ? effectiveGlow(context, GlowLevel.g2)
                      : GlowLevel.none,
                ),
                child: SizedBox(
                  height: HudTheme.of(context).compact ? 44 : 36,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Sp.s3),
                    child: Center(
                      widthFactor: 1,
                      child: HudText(
                        s.name,
                        style: t.label,
                        color: on ? c.onFill : col,
                        glow: GlowLevel.none,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        HudButton.secondary(
          label: S.addSubject,
          onPressed: () => openSubjectDialog(context, ref, onCreated: onSelect),
        ),
        if (subjects.isEmpty)
          for (final (name, accent) in const [
            ('FOCUS', 'live'),
            ('STUDY', 'info'),
            ('WORK', 'primaryHot'),
          ])
            HudChip(
              label: '+ $name',
              onTap: () async {
                final id = await ref
                    .read(studyRepositoryProvider)
                    .saveSubject(Subject(name: name, accent: accent));
                onSelect(id);
              },
            ),
      ],
    );
  }
}

/// Create a subject (name + accent colour).
Future<void> openSubjectDialog(
  BuildContext context,
  WidgetRef ref, {
  ValueChanged<String>? onCreated,
}) => showHudDialog<void>(
  context: context,
  title: S.newSubject,
  body: _SubjectForm(onCreated: onCreated),
  actions: const [],
);

class _SubjectForm extends ConsumerStatefulWidget {
  const _SubjectForm({this.onCreated});
  final ValueChanged<String>? onCreated;
  @override
  ConsumerState<_SubjectForm> createState() => _SubjectFormState();
}

class _SubjectFormState extends ConsumerState<_SubjectForm> {
  final _name = TextEditingController();
  String _accent = 'info';
  bool _tried = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _tried = true);
    if (_name.text.trim().isEmpty) return;
    final id = await ref
        .read(studyRepositoryProvider)
        .saveSubject(
          Subject(name: _name.text.trim().toUpperCase(), accent: _accent),
        );
    widget.onCreated?.call(id);
    if (!mounted) return;
    showHudToast(context, S.subjectSaved);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HudTextField(
          label: S.subjectName,
          controller: _name,
          hint: S.subjectNameHint,
          error: _tried && _name.text.trim().isEmpty ? S.errName : null,
          onSubmitted: (_) => _save(),
        ),
        const SizedBox(height: Sp.s4),
        HudText(S.fieldAccent, style: t.label),
        const SizedBox(height: Sp.s2),
        Wrap(
          spacing: Sp.s2,
          children: [
            for (final a in habitAccents)
              Interactive(
                onTap: () => setState(() => _accent = a),
                semanticLabel: a,
                toggled: a == _accent,
                builder: (context, s) => CustomPaint(
                  painter: ChamferFramePainter(
                    fill: accentColor(c, a),
                    frame: a == _accent ? c.title : accentColor(c, a),
                    frameWidth: a == _accent ? Stroke.heavy : Stroke.hairline,
                    cut: Chamfer.s,
                    corners: Corners.signature,
                  ),
                  child: const SizedBox.square(dimension: 40),
                ),
              ),
          ],
        ),
        const SizedBox(height: Sp.s5),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: Sp.s3,
          children: [
            HudButton.secondary(
              label: S.cancel,
              onPressed: () => Navigator.of(context).pop(),
            ),
            HudButton(label: S.save, onPressed: _save),
          ],
        ),
      ],
    );
  }
}

class _PomodoroSetup extends StatelessWidget {
  const _PomodoroSetup();

  @override
  Widget build(BuildContext context) {
    final s = AppSettingsScope.of(context);
    final t = HudType.of(context);
    Widget row(String label, Widget control) => Padding(
      padding: const EdgeInsets.symmetric(vertical: Sp.s2),
      child: Row(
        children: [
          Expanded(child: HudText(label, style: t.label)),
          control,
        ],
      ),
    );
    String two(int v) => v.toString().padLeft(2, '0');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        row(
          S.focusMin,
          MiniStepper(
            value: s.focusMin,
            target: 180,
            step: 5,
            label: S.focusMin,
            format: two,
            onChanged: (v) => s.focusMin = v,
          ),
        ),
        row(
          S.shortMin,
          MiniStepper(
            value: s.shortMin,
            target: 60,
            label: S.shortMin,
            format: two,
            onChanged: (v) => s.shortMin = v,
          ),
        ),
        row(
          S.longMin,
          MiniStepper(
            value: s.longMin,
            target: 120,
            step: 5,
            label: S.longMin,
            format: two,
            onChanged: (v) => s.longMin = v,
          ),
        ),
        row(
          S.cycles,
          MiniStepper(
            value: s.cyclesBeforeLong,
            target: 12,
            label: S.cycles,
            format: two,
            onChanged: (v) => s.cyclesBeforeLong = v,
          ),
        ),
        row(
          S.autoAdvance,
          HudToggle(
            value: s.autoAdvance,
            semanticLabel: S.autoAdvance,
            onChanged: (v) => s.autoAdvance = v,
          ),
        ),
        row(
          S.weeklyTarget,
          MiniStepper(
            value: s.weeklyStudyMin,
            target: 10080,
            step: 30,
            label: S.weeklyTarget,
            format: (v) => '$v',
            onChanged: (v) => s.weeklyStudyMin = v,
          ),
        ),
      ],
    );
  }
}

/// Today / week / month totals per subject, and the session log.
class _TodayPanel extends ConsumerStatefulWidget {
  const _TodayPanel();
  @override
  ConsumerState<_TodayPanel> createState() => _TodayPanelState();
}

final _sessionsProvider =
    StreamProvider.family<List<StudySession>, (LocalDate, LocalDate)>(
      (ref, r) => ref.watch(studyRepositoryProvider).watchSessions(r.$1, r.$2),
    );

class _TodayPanelState extends ConsumerState<_TodayPanel> {
  LogRange _range = LogRange.day;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final today = ref.watch(todayProvider).value;
    if (today == null) return const HudLoading(text: S.loading);
    final ws = ref.watch(weekStartProvider);
    final from = switch (_range) {
      LogRange.day => today,
      LogRange.week => today.startOfWeek(ws),
      LogRange.month => today.startOfMonth,
    };
    final sessions =
        ref.watch(_sessionsProvider((from, today))).value ??
        const <StudySession>[];
    final subjects = {
      for (final s in ref.watch(subjectsProvider).value ?? const <Subject>[])
        s.id: s,
    };
    final totalMs = sessions.fold<int>(0, (a, s) => a + s.accumulatedMs);
    final per = <String, int>{};
    for (final s in sessions) {
      per[s.subjectId] = (per[s.subjectId] ?? 0) + s.accumulatedMs;
    }
    final order = per.keys.toList()..sort((a, b) => per[b]! - per[a]!);
    final maxMs = order.isEmpty ? 1 : per[order.first]!;
    String hm(int ms) {
      final m = ms ~/ 60000;
      return '${m ~/ 60}H ${(m % 60).toString().padLeft(2, '0')}M';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HudPanel(
          title: S.timerToday,
          lamp: totalMs > 0 ? LampState.live : LampState.idle,
          action: HudSegmented<LogRange>(
            options: const {
              LogRange.day: S.rangeDay,
              LogRange.week: S.rangeWeek,
              LogRange.month: S.rangeMonth,
            },
            selected: _range,
            onChanged: (v) => setState(() => _range = v),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: Sp.s6,
                runSpacing: Sp.s2,
                children: [
                  _Stat(label: S.totalFocus, value: hm(totalMs), color: c.live),
                  _Stat(
                    label: S.sessions,
                    value: '${sessions.length}',
                    color: c.primary,
                  ),
                ],
              ),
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
                          color: subjects[id] == null
                              ? c.dim
                              : accentColor(c, subjects[id]!.accent),
                          maxLines: 1,
                        ),
                      ),
                      Expanded(child: SegmentedBar(value: per[id]! / maxMs)),
                      const SizedBox(width: Sp.s2),
                      SizedBox(
                        width: 72,
                        child: HudText(
                          hm(per[id]!),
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
        const SizedBox(height: Sp.s3),
        HudPanel(
          title: S.timerLog,
          staggerIndex: 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (sessions.isEmpty) HudText('--', style: t.caption),
              for (final (i, s) in sessions.reversed.take(30).indexed)
                StaggerIn(
                  key: ValueKey(s.id),
                  index: i,
                  child: _SessionRow(
                    session: s,
                    subject: subjects[s.subjectId],
                    showDate: _range != LogRange.day,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.color});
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

class _SessionRow extends ConsumerWidget {
  const _SessionRow({
    required this.session,
    required this.subject,
    required this.showDate,
  });
  final StudySession session;
  final Subject? subject;
  final bool showDate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final start = DateTime.fromMillisecondsSinceEpoch(
      session.startUtc,
      isUtc: true,
    ).toLocal();
    final col = subject == null ? c.dim : accentColor(c, subject!.accent);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: Sp.s2),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: c.primary.withValues(alpha: 0.2),
            width: Stroke.hairline,
          ),
        ),
      ),
      child: Row(
        children: [
          Container(width: 3, height: 28, color: col),
          const SizedBox(width: Sp.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HudText(
                  subject?.name ?? '--',
                  style: t.label,
                  color: col,
                  maxLines: 1,
                ),
                HudText(
                  '${showDate ? '${session.date.key.substring(5)}  ' : ''}${hhmm(start.hour * 60 + start.minute)}  ${session.mode == StudyMode.pomodoro ? S.modePomodoro : S.modeStopwatch}',
                  style: t.caption,
                ),
              ],
            ),
          ),
          HudText(
            stopwatchText(session.accumulatedMs),
            style: t.label,
            color: c.live,
          ),
        ],
      ),
    );
  }
}
