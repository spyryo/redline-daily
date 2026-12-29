/// The numbers that can be logged for a day. [name] is what is stored, so
/// never rename an entry.
enum Metric {
  sleep('SLEEP', 'H', 0, 14, 0.5, 7.5, decimals: 1),
  soreness('SORENESS', '/5', 1, 5, 1, 2),
  effort('EFFORT', '/10', 1, 10, 1, 6),
  weight('WEIGHT', 'KG', 25, 250, 0.1, 70, decimals: 1),
  waist('WAIST', 'CM', 40, 200, 0.5, 80, decimals: 1),
  rideMinutes('RIDE TIME', 'MIN', 0, 720, 5, 45),
  avgHr('AVG HEART RATE', 'BPM', 40, 230, 1, 140),
  avgSpeed('AVG SPEED', 'KM/H', 0, 90, 0.5, 22, decimals: 1),
  thresholdHr('THRESHOLD HR', 'BPM', 80, 220, 1, 170);

  const Metric(
    this.label,
    this.unit,
    this.min,
    this.max,
    this.step,
    this.typical, {
    this.decimals = 0,
  });
  final String label, unit;
  final double min, max, step;

  /// Where [+] starts when nothing was ever logged.
  final double typical;
  final int decimals;

  /// Asked every day; the rest sit under MORE.
  bool get main => index <= Metric.waist.index;

  String format(double v) => decimals == 0
      ? v.round().toString()
      : v.toStringAsFixed(v == v.roundToDouble() ? 0 : decimals);

  String withUnit(double v) =>
      '${format(v)}${unit.startsWith('/') ? '' : ' '}$unit';

  /// Null when the text is not a number this metric can hold.
  double? parse(String s) {
    final v = double.tryParse(s.trim().replaceAll(',', '.'));
    return v == null || !v.isFinite || v < min || v > max ? null : v;
  }

  static Metric? byName(String n) => values.asNameMap()[n];
}

/// How hard to train today, from last night's sleep and soreness.
enum Readiness {
  go('GO AS PLANNED'),
  half('DO HALF THE HARD PART'),
  rest('REST, OR 20 MIN VERY EASY');

  const Readiness(this.advice);
  final String advice;
}

/// The worse of the two decides. Null until one of them is known.
Readiness? readiness({double? sleep, double? soreness}) {
  if (sleep == null && soreness == null) return null;
  if ((sleep != null && sleep < 5.5) || (soreness != null && soreness >= 4)) {
    return Readiness.rest;
  }
  if ((sleep != null && sleep < 6.5) || (soreness != null && soreness >= 3)) {
    return Readiness.half;
  }
  return Readiness.go;
}
