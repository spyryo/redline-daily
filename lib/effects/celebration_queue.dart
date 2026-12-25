import 'dart:async';

/// Full-screen celebrations take turns: finishing a focus session often
/// raises the rank too, and two overlays at once would hide each other.
abstract final class CelebrationQueue {
  static DateTime _freeAt = DateTime.fromMillisecondsSinceEpoch(0);

  static void run(Duration length, void Function() show) {
    final now = DateTime.now();
    final wait = _freeAt.difference(now);
    if (wait <= Duration.zero) {
      _freeAt = now.add(length);
      show();
    } else {
      _freeAt = _freeAt.add(length);
      Timer(wait, show);
    }
  }
}
