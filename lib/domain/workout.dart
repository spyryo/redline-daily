import 'dart:convert';

/// A note as separate lines. Imported plans join theirs with `  //  `.
List<String> noteLines(String? note) => [
  for (final l in (note ?? '').split(RegExp(r'\r?\n|\s{2,}//\s{2,}')))
    if (l.trim().isNotEmpty) l.trim(),
];

/// One stretch of a guided workout. Zone 0 is a break off the bike.
class WorkoutStep {
  const WorkoutStep(this.seconds, this.zone, {this.cue = '', this.rpm = ''});
  final int seconds, zone;
  final String cue, rpm;

  @override
  String toString() => '$seconds Z$zone "$cue" $rpm';
}

const zoneNames = [
  'OFF THE BIKE',
  'RECOVERY',
  'ENDURANCE',
  'TEMPO',
  'THRESHOLD',
  'VO2 MAX',
  'SPRINT',
];

/// How each zone should feel: the talk test needs no gadgets.
const zoneTalk = [
  'Get off and stretch',
  'You can sing',
  'Full sentences',
  'Short sentences',
  'A few words',
  'One word',
  'Cannot talk',
];

/// Heart-rate range of a zone from the threshold heart rate, or null when it
/// is no guide (breaks, and sprints too short for the heart to follow).
(int?, int)? zoneBpm(int zone, double thresholdHr) {
  int f(double x) => (thresholdHr * x).round();
  return switch (zone) {
    1 => (null, f(.80)),
    2 => (f(.81), f(.89)),
    3 => (f(.90), f(.93)),
    4 => (f(.94), f(.99)),
    5 => (f(1), f(1.06)),
    _ => null,
  };
}

final _number = RegExp(r'^\d+[.)]\s+');
final _sets = RegExp(r'^(\d{1,2})\s*x\s*\[(.+)\]$', caseSensitive: false);
final _one = RegExp(
  r'^(\d+)(?::(\d{2}))?\s*(min|s|sec)\s+(?:z([1-6])|(off(?:\s+the)?\s+bike))\b\s*(?:\((.*)\))?$',
  caseSensitive: false,
);
final _rpm = RegExp(
  r'(?:^|,)\s*(\d+(?:-\d+)?\+?)\s*rpm\s*$',
  caseSensitive: false,
);

/// The timed steps written in a note, in riding order with repeats laid out.
/// Lines that are not steps are left out; no steps at all means the task has
/// nothing to time.
///
///     8 min Z1 (easy, 80-90 rpm)
///     5 x [ 1 min Z4 (hard, 95 rpm) + 1:30 min Z1 (spin) ]
///     2 min off bike (stretch)
List<WorkoutStep> parseWorkout(String? note) {
  final out = <WorkoutStep>[];
  for (final line in noteLines(note)) {
    final l = line.replaceFirst(_number, '');
    final sets = _sets.firstMatch(l);
    if (sets == null) {
      final s = _step(l);
      if (s != null) out.add(s);
      continue;
    }
    final block = [for (final p in _parts(sets.group(2)!)) _step(p)];
    // A block with a part we cannot read would time the wrong workout.
    if (block.contains(null)) continue;
    for (var i = 0; i < int.parse(sets.group(1)!); i++) {
      out.addAll(block.cast<WorkoutStep>());
    }
  }
  return out;
}

/// Splits on `+` outside brackets, so "110+ rpm" stays whole.
List<String> _parts(String s) {
  final out = <String>[];
  var depth = 0, from = 0;
  for (var i = 0; i < s.length; i++) {
    if (s[i] == '(') depth++;
    if (s[i] == ')') depth--;
    if (s[i] == '+' && depth == 0) {
      out.add(s.substring(from, i));
      from = i + 1;
    }
  }
  return out..add(s.substring(from));
}

WorkoutStep? _step(String s) {
  final m = _one.firstMatch(s.trim());
  if (m == null) return null;
  final n = int.parse(m.group(1)!);
  final colon = m.group(2);
  final secs = colon != null
      ? n * 60 + int.parse(colon)
      : m.group(3)!.toLowerCase() == 'min'
      ? n * 60
      : n;
  if (secs <= 0) return null;
  var cue = (m.group(6) ?? '').trim();
  final r = _rpm.firstMatch(cue);
  if (r != null) cue = cue.substring(0, r.start).trim();
  return WorkoutStep(
    secs,
    int.parse(m.group(4) ?? '0'),
    cue: cue,
    rpm: r?.group(1) ?? '',
  );
}

/// Where a guided workout stands. The clock is the truth, not a counter, so
/// it stays right if the app sleeps or is closed on the way.
class WorkoutRun {
  const WorkoutRun({
    required this.taskId,
    required this.title,
    required this.steps,
    this.doneMs = 0,
    this.skippedMs = 0,
    this.runningSince,
  });
  final String taskId, title;
  final List<WorkoutStep> steps;

  /// Position in the plan when the clock last started or stopped.
  final int doneMs;

  /// Part of the position that was skipped, not ridden.
  final int skippedMs;

  /// Null while paused.
  final int? runningSince;

  bool get running => runningSince != null;
  int get totalMs => steps.fold(0, (a, s) => a + s.seconds * 1000);

  int positionMs(int now) =>
      (doneMs + (running ? now - runningSince! : 0)).clamp(0, totalMs);
  int riddenMs(int now) => positionMs(now) - skippedMs;
  bool finished(int now) => positionMs(now) >= totalMs;

  /// Index of the current step and the time left in it. Past the end it is
  /// the last step with nothing left.
  (int, int) at(int now) {
    var left = positionMs(now);
    for (final (i, s) in steps.indexed) {
      if (left < s.seconds * 1000) return (i, s.seconds * 1000 - left);
      left -= s.seconds * 1000;
    }
    return (steps.length - 1, 0);
  }

  WorkoutRun _with(int done, int skipped, int? since) => WorkoutRun(
    taskId: taskId,
    title: title,
    steps: steps,
    doneMs: done,
    skippedMs: skipped,
    runningSince: since,
  );

  WorkoutRun resume(int now) => running ? this : _with(doneMs, skippedMs, now);
  WorkoutRun pause(int now) => _with(positionMs(now), skippedMs, null);

  /// Jumps to the start of the next step.
  WorkoutRun skip(int now) {
    final left = at(now).$2;
    return _with(
      positionMs(now) + left,
      skippedMs + left,
      running ? now : null,
    );
  }

  /// Back to the start of this step, or of the one before when this one has
  /// only just begun.
  WorkoutRun back(int now) {
    final (i, left) = at(now);
    final into = steps[i].seconds * 1000 - left;
    final prev = into < 3000 && i > 0 ? steps[i - 1].seconds * 1000 : 0;
    final pos = positionMs(now) - into - prev;
    return _with(pos, skippedMs.clamp(0, pos), running ? now : null);
  }

  String encode() => jsonEncode({
    'task': taskId,
    'title': title,
    'done': doneMs,
    'skipped': skippedMs,
    'since': runningSince,
    'steps': [
      for (final s in steps) [s.seconds, s.zone, s.cue, s.rpm],
    ],
  });

  static WorkoutRun? tryDecode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final m = jsonDecode(raw) as Map;
      final steps = [
        for (final s in m['steps'] as List)
          WorkoutStep(
            s[0] as int,
            (s[1] as int).clamp(0, 6),
            cue: s[2] as String,
            rpm: s[3] as String,
          ),
      ];
      if (steps.isEmpty) return null;
      return WorkoutRun(
        taskId: m['task'] as String,
        title: m['title'] as String,
        steps: steps,
        doneMs: m['done'] as int,
        skippedMs: m['skipped'] as int,
        runningSince: m['since'] as int?,
      );
    } catch (_) {
      return null;
    }
  }
}
