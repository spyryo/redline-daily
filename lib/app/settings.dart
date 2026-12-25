import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories.dart';
import '../theme/crt_settings.dart';

/// `glass`: shown as AZURE, the default. Sky-blue frosted panels over a photo (no CRT layer).
/// `slate`: calm modern dark mode with rounded cards and clean body font.
enum ThemePref { dark, light, system, glass, slate }

/// Screen-shake amplitude (spec 15.7): Low = 2 px, High = 5 px.
enum ShakeLevel { off, low, high }

/// App-wide settings, persisted through [SettingsRepository].
///
/// Keys starting with `local.` are device-specific (CRT, motion, sound,
/// rail) and never exported or synced. The rest (theme, week start,
/// backfill limit, attendance rules) belong to the user and are synced.
/// Each value is saved only when it changes, so its `updatedAt` stays
/// meaningful for last-write-wins.
class AppSettings extends ChangeNotifier {
  AppSettings({CrtIntensity? crt}) : _crt = crt ?? defaultCrt();

  /// Full on desktop, Low on phones (spec 4).
  static CrtIntensity defaultCrt() =>
      defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS
      ? CrtIntensity.low
      : CrtIntensity.full;

  static const kTheme = 'display.theme';
  static const kCrt = 'local.display.crt';
  static const kCleanFont = 'local.display.clean_font';
  static const kReducedMotion = 'local.display.reduced_motion';
  static const kRail = 'local.display.rail_collapsed';
  static const kShake = 'local.display.shake';
  static const kSoundOn = 'local.audio.enabled';
  static const kVolume = 'local.audio.volume';
  static const kWeekStart = 'general.week_start';
  static const kBackfill = 'habits.backfill_days';
  static const kOffDays = 'attendance.off_days';
  static const kTarget = 'attendance.target';
  static const kFocus = 'timer.focus_min';
  static const kShort = 'timer.short_min';
  static const kLong = 'timer.long_min';
  static const kCycles = 'timer.cycles';
  static const kAuto = 'timer.auto_advance';
  static const kWeeklyStudy = 'timer.weekly_target_min';
  static const kNotifyHabits = 'local.notify.habits';
  static const kNotifyTasks = 'local.notify.tasks';
  static const kNotifyTimer = 'local.notify.timer';
  static const kNotifyRecaps = 'local.notify.recaps';
  static const kSummary = 'local.notify.summary_min';
  static const kNudge = 'local.notify.nudge_min';

  ThemePref _theme = ThemePref.glass;
  CrtIntensity _crt;
  bool _cleanFont = false;
  bool _reducedMotion = false;
  bool _railCollapsed = false;
  ShakeLevel _shake = ShakeLevel.low;
  bool _soundOn = true;
  double _volume = 0.7;
  int _weekStart = DateTime.monday;
  int _backfillDays = 14;
  Set<int> _offDays = const {DateTime.sunday};
  int _targetPercent = 75;
  int _focusMin = 25, _shortMin = 5, _longMin = 15, _cycles = 4;
  bool _autoAdvance = false;
  int _weeklyStudyMin = 600;
  bool _notifyHabits = true, _notifyTasks = true, _notifyTimer = true;
  bool _notifyRecaps = true;
  int? _summaryMinute = 8 * 60;
  int? _nudgeMinute = 20 * 60;
  String? _degradeNote;

  ThemePref get theme => _theme;
  CrtIntensity get crt => _crt;
  bool get cleanFont => _cleanFont;

  /// User override on top of the OS reduced-motion flag.
  bool get reducedMotion => _reducedMotion;
  bool get railCollapsed => _railCollapsed;
  ShakeLevel get shake => _shake;
  bool get soundOn => _soundOn;

  /// Sound-effect volume 0..1.
  double get volume => _volume;

  /// 1 = Monday ... 7 = Sunday.
  int get weekStart => _weekStart;

  /// How many past days can be marked from habit history.
  int get backfillDays => _backfillDays;

  /// Weekdays that never count for attendance.
  Set<int> get offDays => _offDays;
  int get targetPercent => _targetPercent;
  int get focusMin => _focusMin;
  int get shortMin => _shortMin;
  int get longMin => _longMin;
  int get cyclesBeforeLong => _cycles;
  bool get autoAdvance => _autoAdvance;

  /// Weekly study target in minutes (feeds the style rank in Stage 7).
  int get weeklyStudyMin => _weeklyStudyMin;

  bool get notifyHabits => _notifyHabits;
  bool get notifyTasks => _notifyTasks;
  bool get notifyTimer => _notifyTimer;
  bool get notifyRecaps => _notifyRecaps;

  /// Morning plan time (minutes after midnight), null = off.
  int? get summaryMinute => _summaryMinute;

  /// Evening STREAK AT RISK time, null = off.
  int? get nudgeMinute => _nudgeMinute;

  /// Set when the frame monitor stepped CRT intensity down.
  String? get degradeNote => _degradeNote;

  set theme(ThemePref v) => _set(kTheme, () => _theme = v);
  set crt(CrtIntensity v) => _set(kCrt, () {
    _crt = v;
    _degradeNote = null;
  });
  set cleanFont(bool v) => _set(kCleanFont, () => _cleanFont = v);
  set reducedMotion(bool v) => _set(kReducedMotion, () => _reducedMotion = v);
  set railCollapsed(bool v) => _set(kRail, () => _railCollapsed = v);
  set shake(ShakeLevel v) => _set(kShake, () => _shake = v);
  set soundOn(bool v) => _set(kSoundOn, () => _soundOn = v);
  set volume(double v) => _set(kVolume, () => _volume = v.clamp(0.0, 1.0));
  set weekStart(int v) => _set(kWeekStart, () => _weekStart = v.clamp(1, 7));
  set backfillDays(int v) =>
      _set(kBackfill, () => _backfillDays = v.clamp(0, 365));
  set offDays(Set<int> v) =>
      _set(kOffDays, () => _offDays = Set.unmodifiable(v));
  set focusMin(int v) => _set(kFocus, () => _focusMin = v.clamp(1, 180));
  set shortMin(int v) => _set(kShort, () => _shortMin = v.clamp(1, 60));
  set longMin(int v) => _set(kLong, () => _longMin = v.clamp(1, 120));
  set cyclesBeforeLong(int v) => _set(kCycles, () => _cycles = v.clamp(1, 12));
  set autoAdvance(bool v) => _set(kAuto, () => _autoAdvance = v);
  set weeklyStudyMin(int v) =>
      _set(kWeeklyStudy, () => _weeklyStudyMin = v.clamp(0, 10080));
  set notifyHabits(bool v) => _set(kNotifyHabits, () => _notifyHabits = v);
  set notifyTasks(bool v) => _set(kNotifyTasks, () => _notifyTasks = v);
  set notifyTimer(bool v) => _set(kNotifyTimer, () => _notifyTimer = v);
  set notifyRecaps(bool v) => _set(kNotifyRecaps, () => _notifyRecaps = v);
  set summaryMinute(int? v) =>
      _set(kSummary, () => _summaryMinute = v?.clamp(0, 1439));
  set nudgeMinute(int? v) =>
      _set(kNudge, () => _nudgeMinute = v?.clamp(0, 1439));
  set targetPercent(int v) =>
      _set(kTarget, () => _targetPercent = v.clamp(1, 100));

  /// Puts every setting back to its first-run value (RESET SETTINGS).
  /// Data, sync identity and the timer state are not touched.
  void resetToDefaults() {
    theme = ThemePref.glass;
    crt = defaultCrt();
    cleanFont = false;
    reducedMotion = false;
    railCollapsed = false;
    shake = ShakeLevel.low;
    soundOn = true;
    volume = 0.7;
    weekStart = DateTime.monday;
    backfillDays = 14;
    offDays = const {DateTime.sunday};
    targetPercent = 75;
    focusMin = 25;
    shortMin = 5;
    longMin = 15;
    cyclesBeforeLong = 4;
    autoAdvance = false;
    weeklyStudyMin = 600;
    notifyHabits = true;
    notifyTasks = true;
    notifyTimer = true;
    notifyRecaps = true;
    summaryMinute = 8 * 60;
    nudgeMinute = 20 * 60;
  }

  /// Called by the frame monitor. Returns false when already Off.
  bool degradeOneStep(String note) {
    if (_crt == CrtIntensity.off) return false;
    _set(kCrt, () {
      _crt = CrtIntensity.values[_crt.index - 1];
      _degradeNote = note;
    });
    return true;
  }

  SettingsRepository? _repo;

  void _set(String key, VoidCallback f) {
    final before = _encode(key);
    f();
    final after = _encode(key);
    notifyListeners();
    if (before != after) _repo?.set(key, after);
  }

  String _encode(String key) => switch (key) {
    kTheme => _theme.name,
    kCrt => _crt.name,
    kCleanFont => '$_cleanFont',
    kReducedMotion => '$_reducedMotion',
    kRail => '$_railCollapsed',
    kShake => _shake.name,
    kSoundOn => '$_soundOn',
    kVolume => '$_volume',
    kWeekStart => '$_weekStart',
    kBackfill => '$_backfillDays',
    kOffDays => jsonEncode(_offDays.toList()..sort()),
    kTarget => '$_targetPercent',
    kFocus => '$_focusMin',
    kShort => '$_shortMin',
    kLong => '$_longMin',
    kCycles => '$_cycles',
    kAuto => '$_autoAdvance',
    kWeeklyStudy => '$_weeklyStudyMin',
    kNotifyHabits => '$_notifyHabits',
    kNotifyTasks => '$_notifyTasks',
    kNotifyTimer => '$_notifyTimer',
    kNotifyRecaps => '$_notifyRecaps',
    kSummary => '${_summaryMinute ?? 'off'}',
    kNudge => '${_nudgeMinute ?? 'off'}',
    _ => throw ArgumentError(key),
  };

  /// Loads saved values, then saves every later change.
  Future<void> attach(SettingsRepository repo) async {
    T? pick<T extends Enum>(List<T> values, String? name) =>
        values.where((v) => v.name == name).firstOrNull;
    final g = <String, String?>{
      for (final k in [
        kTheme,
        kCrt,
        kCleanFont,
        kReducedMotion,
        kRail,
        kShake,
        kSoundOn,
        kVolume,
        kWeekStart,
        kBackfill,
        kOffDays,
        kTarget,
        kFocus,
        kShort,
        kLong,
        kCycles,
        kAuto,
        kWeeklyStudy,
        kNotifyHabits,
        kNotifyTasks,
        kNotifyTimer,
        kNotifyRecaps,
        kSummary,
        kNudge,
      ])
        k: await repo.get(k),
    };
    _theme = pick(ThemePref.values, g[kTheme]) ?? _theme;
    _crt = pick(CrtIntensity.values, g[kCrt]) ?? _crt;
    _shake = pick(ShakeLevel.values, g[kShake]) ?? _shake;
    bool? b(String k) => g[k] == null ? null : g[k] == 'true';
    _cleanFont = b(kCleanFont) ?? _cleanFont;
    _reducedMotion = b(kReducedMotion) ?? _reducedMotion;
    _railCollapsed = b(kRail) ?? _railCollapsed;
    _soundOn = b(kSoundOn) ?? _soundOn;
    _volume = double.tryParse(g[kVolume] ?? '')?.clamp(0.0, 1.0) ?? _volume;
    _weekStart = int.tryParse(g[kWeekStart] ?? '')?.clamp(1, 7) ?? _weekStart;
    _backfillDays =
        int.tryParse(g[kBackfill] ?? '')?.clamp(0, 365) ?? _backfillDays;
    _targetPercent =
        int.tryParse(g[kTarget] ?? '')?.clamp(1, 100) ?? _targetPercent;
    int intOr(String k, int d, int lo, int hi) =>
        int.tryParse(g[k] ?? '')?.clamp(lo, hi) ?? d;
    _focusMin = intOr(kFocus, _focusMin, 1, 180);
    _shortMin = intOr(kShort, _shortMin, 1, 60);
    _longMin = intOr(kLong, _longMin, 1, 120);
    _cycles = intOr(kCycles, _cycles, 1, 12);
    _weeklyStudyMin = intOr(kWeeklyStudy, _weeklyStudyMin, 0, 10080);
    _autoAdvance = b(kAuto) ?? _autoAdvance;
    _notifyHabits = b(kNotifyHabits) ?? _notifyHabits;
    _notifyTasks = b(kNotifyTasks) ?? _notifyTasks;
    _notifyTimer = b(kNotifyTimer) ?? _notifyTimer;
    _notifyRecaps = b(kNotifyRecaps) ?? _notifyRecaps;
    int? optMinute(String k, int? d) {
      final v = g[k];
      if (v == null) return d;
      if (v == 'off') return null;
      return int.tryParse(v)?.clamp(0, 1439) ?? d;
    }

    _summaryMinute = optMinute(kSummary, _summaryMinute);
    _nudgeMinute = optMinute(kNudge, _nudgeMinute);
    final od = g[kOffDays];
    if (od != null) {
      try {
        final list = jsonDecode(od);
        if (list is List) {
          _offDays = Set.unmodifiable(
            list.whereType<int>().where((d) => d >= 1 && d <= 7),
          );
        }
      } on FormatException {
        // keep default
      }
    }
    _repo = repo;
    notifyListeners();
  }
}

/// The same [AppSettings] for providers; RedlineApp overrides it.
final appSettingsProvider = Provider<AppSettings>((ref) => AppSettings());

/// Rebuilds dependents when any setting changes.
T watchSetting<T>(Ref ref, T Function(AppSettings s) pick) {
  final s = ref.watch(appSettingsProvider);
  final value = pick(s);
  void listener() {
    if (pick(s) != value) ref.invalidateSelf();
  }

  s.addListener(listener);
  ref.onDispose(() => s.removeListener(listener));
  return value;
}

class AppSettingsScope extends InheritedNotifier<AppSettings> {
  const AppSettingsScope({
    super.key,
    required AppSettings settings,
    required super.child,
  }) : super(notifier: settings);

  static AppSettings of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppSettingsScope>()!.notifier!;

  /// Read without subscribing (for callbacks).
  static AppSettings read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppSettingsScope>()!.notifier!;
}
