/// Style score and rank (spec 7). All weights and thresholds live here.
library;

/// Score weights (sum = 1).
const kWeightConsistency7 = 0.50;
const kWeightConsistency30 = 0.20;
const kWeightStreak = 0.15;
const kWeightStudy = 0.10;
const kWeightAttendance = 0.05;

/// Overall streak length that earns the full streak bonus.
const kStreakForFullBonus = 30;

enum Rank {
  d('D', 0),
  c('C', 20),
  b('B', 40),
  a('A', 60),
  s('S', 80),
  sss('SSS', 95);

  const Rank(this.label, this.minScore);
  final String label;

  /// Lowest whole score that reaches this rank.
  final int minScore;

  Rank? get next =>
      index + 1 < Rank.values.length ? Rank.values[index + 1] : null;

  static Rank forScore(num score) {
    final s = score.floor();
    for (final r in Rank.values.reversed) {
      if (s >= r.minScore) return r;
    }
    return Rank.d;
  }
}

class StyleInputs {
  const StyleInputs({
    required this.consistency7,
    required this.consistency30,
    required this.overallStreak,
    required this.weeklyStudyMinutes,
    required this.weeklyStudyTarget,
    required this.attendancePercent,
    required this.attendanceTargetPercent,
  });

  /// 0..1 or null when nothing was due.
  final double? consistency7, consistency30;
  final int overallStreak;
  final int weeklyStudyMinutes, weeklyStudyTarget;

  /// 0..100 or null when no attendance has been recorded.
  final double? attendancePercent;
  final int attendanceTargetPercent;
}

class StyleScore {
  const StyleScore(this.score, this.parts);

  /// 0..100.
  final double score;

  /// Weighted contribution of each part (0..100 each, summing to [score]).
  final Map<String, double> parts;

  Rank get rank => Rank.forScore(score);
  int get display => score.floor();

  /// 0..1 progress from this rank's floor to the next rank's floor.
  double get toNext {
    final r = rank, n = r.next;
    if (n == null) return 1;
    return ((score - r.minScore) / (n.minScore - r.minScore)).clamp(0.0, 1.0);
  }
}

/// `score = 100 * (0.50 c7 + 0.20 c30 + 0.15 streak + 0.10 study + 0.05 att)`.
///
/// Choices where the spec is silent (documented for review):
/// * nothing due yet -> consistency 0;
/// * weekly study target of 0 -> study bonus 1;
/// * no attendance recorded -> attendance bonus 1 (untracked is not punished).
StyleScore computeStyleScore(StyleInputs i) {
  final c7 = (i.consistency7 ?? 0).clamp(0.0, 1.0);
  final c30 = (i.consistency30 ?? 0).clamp(0.0, 1.0);
  final streak = (i.overallStreak / kStreakForFullBonus).clamp(0.0, 1.0);
  final study = i.weeklyStudyTarget <= 0
      ? 1.0
      : (i.weeklyStudyMinutes / i.weeklyStudyTarget).clamp(0.0, 1.0);
  final att = i.attendancePercent == null
      ? 1.0
      : (i.attendancePercent! >= i.attendanceTargetPercent
            ? 1.0
            : (i.attendancePercent! / i.attendanceTargetPercent).clamp(
                0.0,
                1.0,
              ));
  final parts = {
    'C7': 100 * kWeightConsistency7 * c7,
    'C30': 100 * kWeightConsistency30 * c30,
    'STREAK': 100 * kWeightStreak * streak,
    'STUDY': 100 * kWeightStudy * study,
    'ATTEND': 100 * kWeightAttendance * att,
  };
  final score = parts.values.fold<double>(0, (a, b) => a + b).clamp(0.0, 100.0);
  return StyleScore(score, parts);
}
