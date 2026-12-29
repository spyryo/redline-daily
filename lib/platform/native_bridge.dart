import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Saving and sharing files the way each platform expects.
abstract final class NativeBridge {
  static const _ch = MethodChannel('redline/native');

  static bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Lets the user choose where a document goes. Returns false when they
  /// cancelled. Android has no "save as" in file_selector, which is why
  /// export used to fail there.
  static Future<bool> saveDocument(
    Uint8List bytes, {
    required String name,
    required String mime,
    required XTypeGroup type,
  }) async {
    if (isAndroid) {
      return await _ch.invokeMethod<bool>('saveDocument', {
            'bytes': bytes,
            'name': name,
            'mime': mime,
          }) ??
          false;
    }
    final file = XFile.fromData(bytes, mimeType: mime, name: name);
    if (kIsWeb) {
      await file.saveTo(name);
      return true;
    }
    final to = await getSaveLocation(
      suggestedName: name,
      acceptedTypeGroups: [type],
    );
    if (to == null) return false;
    await file.saveTo(to.path);
    return true;
  }

  /// Android: straight into the gallery (Pictures/Redline Daily).
  /// Elsewhere: a save dialog.
  static Future<bool> saveImage(Uint8List png, String name) async {
    if (isAndroid) {
      return await _ch.invokeMethod<bool>('saveImage', {
            'bytes': png,
            'name': name,
          }) ??
          false;
    }
    return saveDocument(
      png,
      name: name,
      mime: 'image/png',
      type: const XTypeGroup(label: 'PNG', extensions: ['png']),
    );
  }

  /// Android share sheet (Instagram, WhatsApp, ...).
  static Future<void> shareImage(Uint8List png, String name) =>
      _ch.invokeMethod('shareImage', {'bytes': png, 'name': name});

  /// Keeps the screen on while [on] (guided workouts). Best effort.
  static Future<void> keepAwake(bool on) async {
    try {
      if (isAndroid) {
        await _ch.invokeMethod<void>('keepAwake', {'on': on});
      } else if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
        await const MethodChannel(
          'redline/window',
        ).invokeMethod<void>('keepAwake', on);
      }
    } catch (_) {}
  }

  static Future<void> pushWidgets(String json) =>
      _ch.invokeMethod('pushWidgets', {'json': json});

  /// Ticks made on a home-screen widget since the last call, as JSON.
  static Future<String?> peekWidgetTicks() =>
      _ch.invokeMethod<String>('peekWidgetTicks');

  static Future<void> clearWidgetTicks(int count) =>
      _ch.invokeMethod('clearWidgetTicks', {'count': count});

  /// What a widget tap asked for (`focus`), once.
  static Future<String?> takeLaunchAction() =>
      _ch.invokeMethod<String>('takeLaunchAction');

  /// Calls [onWake] when a widget tap or tick reaches the running app.
  static void onWidget(void Function() onWake) {
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'widgetEvent') onWake();
    });
  }
}
