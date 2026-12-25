import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Sound effects (spec 5 / 18.1). File names live in `assets/audio/`.
enum Sfx {
  uiClick('ui_click'),
  uiHover('ui_hover'),
  toggleOn('toggle_on'),
  toggleOff('toggle_off'),
  habitComplete('habit_complete'),
  countInc('count_inc'),
  taskComplete('task_complete'),
  sessionStart('session_start'),
  phaseChange('phase_change'),
  timerEnd('timer_end'),
  rankUp('rank_up'),
  rankDown('rank_down'),
  error('error'),
  glitch('glitch'),
  boot('boot');

  const Sfx(this.file);
  final String file;
}

/// Silent by default (tests); main.dart overrides it with [AudioSoundService].
final soundServiceProvider = Provider<SoundService>(
  (ref) => const SilentSoundService(),
);

abstract class SoundService {
  /// [rate] changes the pitch (e.g. count ticks rising with the count).
  void play(Sfx s, {double rate = 1});
}

/// Used in tests and before audio is ready.
class SilentSoundService implements SoundService {
  const SilentSoundService();
  @override
  void play(Sfx s, {double rate = 1}) {}
}

/// Plays preloaded short effects with `audioplayers`. Two players per
/// effect so quick repeats overlap instead of cutting each other off.
/// Errors never reach the UI: a missing device just means silence.
class AudioSoundService implements SoundService {
  AudioSoundService({required this.enabled, required this.volume});

  final bool Function() enabled;
  final double Function() volume;

  final _players = <Sfx, List<AudioPlayer>>{};
  final _next = <Sfx, int>{};

  Future<void> preload() async {
    AudioCache.instance = AudioCache(prefix: 'assets/audio/');
    for (final s in Sfx.values) {
      try {
        final list = <AudioPlayer>[];
        for (var i = 0; i < 2; i++) {
          final p = AudioPlayer()..setReleaseMode(ReleaseMode.stop);
          if (!kIsWeb) await p.setPlayerMode(PlayerMode.lowLatency);
          await p.setSource(AssetSource('${s.file}.wav'));
          list.add(p);
        }
        _players[s] = list;
      } catch (e) {
        debugPrint('[sound] preload ${s.file} failed: $e');
      }
    }
  }

  @override
  void play(Sfx s, {double rate = 1}) {
    if (!enabled()) return;
    final list = _players[s];
    if (list == null || list.isEmpty) return;
    final i = (_next[s] ?? 0) % list.length;
    _next[s] = i + 1;
    final p = list[i];
    () async {
      try {
        await p.stop();
        await p.setVolume(volume());
        if (rate != 1) await p.setPlaybackRate(rate.clamp(0.5, 2.0));
        await p.resume();
      } catch (_) {
        // ignore: audio is best-effort
      }
    }();
  }
}

/// Makes the sound service reachable from base widgets that have no
/// Riverpod ref (buttons, toggles).
class SoundScope extends InheritedWidget {
  const SoundScope({super.key, required this.service, required super.child});
  final SoundService service;

  static SoundService of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SoundScope>()?.service ??
      const SilentSoundService();

  @override
  bool updateShouldNotify(SoundScope old) => old.service != service;
}
