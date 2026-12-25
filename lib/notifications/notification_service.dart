import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../domain/reminder_plan.dart';
import '../l10n/strings.dart';

/// The user tapped DONE on a habit or task reminder.
class ReminderDone {
  const ReminderDone(this.kind, this.targetId);
  final ReminderKind kind;
  final String targetId;
}

const kActionSnooze = 'snooze', kActionDone = 'done';
const kSnoozeMinutes = 10;

/// Notification payload: the [ReminderSpec.payload] line, then title and
/// body, so SNOOZE can show the same text again without the database.
String encodeNotificationPayload(ReminderSpec r) =>
    '${r.payload}\n${r.title}\n${r.body}';

({ReminderKind kind, String? id, String title, String body})?
decodeNotificationPayload(String? raw) {
  if (raw == null) return null;
  final lines = raw.split('\n');
  final p = parseReminderPayload(lines.first);
  if (p == null) return null;
  return (
    kind: p.$1,
    id: p.$2,
    title: lines.length > 1 ? lines[1] : '',
    body: lines.length > 2 ? lines.sublist(2).join('\n') : '',
  );
}

/// Local notifications (spec 6.4 / 11). Timer alerts in Stage 6; habit and
/// task reminders arrive in Stage 9.
abstract class NotificationService {
  /// A one-off alert now (phase end, timer end).
  Future<void> alert(String title, String body);

  /// Android: an ongoing notification while a timer runs, with a live
  /// chronometer counting to [endsAtUtcMs] (or up from [startedAtUtcMs]).
  Future<void> showOngoing(
    String title, {
    int? endsAtUtcMs,
    int? startedAtUtcMs,
  });
  Future<void> cancelOngoing();

  /// Android: alert at [atUtcMs] even if the app is asleep or killed.
  Future<void> schedulePhaseEnd(int atUtcMs, String title, String body);
  Future<void> cancelPhaseEnd();

  /// Replaces every scheduled habit/task/summary/nudge reminder.
  Future<void> setReminders(List<ReminderSpec> plan);

  /// DONE taps from reminder notifications.
  Stream<ReminderDone> get doneTaps;
}

class NoopNotificationService implements NotificationService {
  const NoopNotificationService();
  @override
  Future<void> alert(String title, String body) async {}
  @override
  Future<void> showOngoing(
    String title, {
    int? endsAtUtcMs,
    int? startedAtUtcMs,
  }) async {}
  @override
  Future<void> cancelOngoing() async {}
  @override
  Future<void> schedulePhaseEnd(int atUtcMs, String title, String body) async {}
  @override
  Future<void> cancelPhaseEnd() async {}
  @override
  Future<void> setReminders(List<ReminderSpec> plan) async {}
  @override
  Stream<ReminderDone> get doneTaps => const Stream.empty();
}

final notificationServiceProvider = Provider<NotificationService>(
  (ref) => const NoopNotificationService(),
);

/// `flutter_local_notifications` on Windows and Android. Failures are
/// logged and swallowed: a missing permission must never break the timer.
class LocalNotificationService implements NotificationService {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const _alertId = 1, _ongoingId = 2, _scheduledId = 3;

  /// Reminder ids are [_reminderBase] + index; snoozes use [_snoozeBase].
  static const _reminderBase = 1000, _snoozeBase = 2000;
  static const _channelReminders = 'reminders';
  final _done = StreamController<ReminderDone>.broadcast();
  int _lastCount = kMaxReminders;
  ReminderDone? _pendingLaunch;
  static const _channelAlerts = 'timer_alerts';
  static const _channelOngoing = 'timer_running';

  bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> init() async {
    if (kIsWeb) return;
    try {
      tzdata.initializeTimeZones();
      _ready =
          await _plugin.initialize(
            onDidReceiveNotificationResponse: _onResponse,
            onDidReceiveBackgroundNotificationResponse: onBackgroundResponse,
            settings: const InitializationSettings(
              android: AndroidInitializationSettings('@mipmap/ic_launcher'),
              windows: WindowsInitializationSettings(
                appName: 'REDLINE DAILY',
                appUserModelId: 'com.redline.redline_daily',
                guid: '6f1c2b9e-3d4a-4e8b-9a7f-2c5d8e1b4a60',
              ),
            ),
          ) ??
          false;
      if (_android) {
        // Android 13+: ask for permission (spec 11). Onboarding asks again
        // with an explanation in Stage 9.
        await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission();
      }
      // DONE pressed while the app was closed: it launched us.
      final launch = await _plugin.getNotificationAppLaunchDetails();
      final lr = launch?.notificationResponse;
      final r = lr == null ? null : _normalize(lr);
      if ((launch?.didNotificationLaunchApp ?? false) && r != null) {
        _pendingLaunch = _doneFrom(r);
      }
    } catch (e) {
      debugPrint('[notify] init failed: $e');
    }
  }

  static ReminderDone? _doneFrom(NotificationResponse r) {
    if (r.actionId != kActionDone) return null;
    final p = decodeNotificationPayload(r.payload);
    if (p == null || p.id == null) return null;
    return ReminderDone(p.kind, p.id!);
  }

  void _onResponse(NotificationResponse raw) {
    final r = _normalize(raw);
    if (r.actionId == kActionSnooze) {
      _guard(() => snooze(_plugin, r));
      return;
    }
    final d = _doneFrom(r);
    if (d != null) _done.add(d);
  }

  @override
  Stream<ReminderDone> get doneTaps async* {
    final p = _pendingLaunch;
    _pendingLaunch = null;
    if (p != null) yield p;
    yield* _done.stream;
  }

  /// Shows the same reminder again in [kSnoozeMinutes].
  static Future<void> snooze(
    FlutterLocalNotificationsPlugin plugin,
    NotificationResponse r,
  ) async {
    final p = decodeNotificationPayload(r.payload);
    if (p == null) return;
    final at = DateTime.now().toUtc().add(
      const Duration(minutes: kSnoozeMinutes),
    );
    await plugin.zonedSchedule(
      id: _snoozeBase + (r.payload.hashCode & 0x3ff),
      scheduledDate: tz.TZDateTime.from(at, tz.UTC),
      notificationDetails: reminderDetails(
        actionable: true,
        payload: r.payload ?? '',
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      title: p.title,
      body: p.body,
      payload: r.payload,
    );
  }

  /// Windows returns only the pressed button's arguments (as both actionId
  /// and payload), so each button carries `<action>|<payload>`.
  static NotificationResponse _normalize(NotificationResponse r) {
    final a = r.actionId;
    if (a == null) return r;
    final i = a.indexOf('|');
    if (i < 0) return r;
    return NotificationResponse(
      notificationResponseType: r.notificationResponseType,
      id: r.id,
      actionId: a.substring(0, i),
      payload: a.substring(i + 1),
      input: r.input,
    );
  }

  static NotificationDetails reminderDetails({
    required bool actionable,
    String payload = '',
  }) => NotificationDetails(
    android: AndroidNotificationDetails(
      _channelReminders,
      'Reminders',
      channelDescription: 'Habit and task reminders, daily plan',
      importance: Importance.high,
      priority: Priority.high,
      actions: actionable
          ? const [
              AndroidNotificationAction(kActionSnooze, S.actionSnooze),
              AndroidNotificationAction(
                kActionDone,
                S.actionDone,
                showsUserInterface: true,
              ),
            ]
          : null,
    ),
    windows: WindowsNotificationDetails(
      actions: actionable
          ? [
              WindowsAction(
                content: S.actionSnooze,
                arguments: '$kActionSnooze|$payload',
              ),
              WindowsAction(
                content: S.actionDone,
                arguments: '$kActionDone|$payload',
              ),
            ]
          : const [],
    ),
  );

  @override
  Future<void> setReminders(List<ReminderSpec> plan) => _guard(() async {
    for (var i = 0; i < _lastCount; i++) {
      await _plugin.cancel(id: _reminderBase + i);
    }
    _lastCount = plan.length;
    for (var i = 0; i < plan.length; i++) {
      final r = plan[i];
      await _plugin.zonedSchedule(
        id: _reminderBase + i,
        scheduledDate: tz.TZDateTime.from(r.at.toUtc(), tz.UTC),
        notificationDetails: reminderDetails(
          actionable: r.actionable,
          payload: encodeNotificationPayload(r),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: r.title,
        body: r.body,
        payload: encodeNotificationPayload(r),
      );
    }
  });

  NotificationDetails get _alertDetails => const NotificationDetails(
    android: AndroidNotificationDetails(
      _channelAlerts,
      'Timer alerts',
      channelDescription: 'Pomodoro phase changes and timer ends',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  Future<void> _guard(Future<void> Function() f) async {
    if (!_ready) return;
    try {
      await f();
    } catch (e) {
      debugPrint('[notify] $e');
    }
  }

  @override
  Future<void> alert(String title, String body) => _guard(
    () => _plugin.show(
      id: _alertId,
      title: title,
      body: body,
      notificationDetails: _alertDetails,
    ),
  );

  @override
  Future<void> showOngoing(
    String title, {
    int? endsAtUtcMs,
    int? startedAtUtcMs,
  }) => _guard(() async {
    if (!_android) return;
    await _plugin.show(
      id: _ongoingId,
      title: title,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channelOngoing,
          'Running timer',
          channelDescription: 'Shown while a study timer runs',
          importance: Importance.low,
          priority: Priority.low,
          ongoing: true,
          autoCancel: false,
          onlyAlertOnce: true,
          showWhen: true,
          usesChronometer: true,
          chronometerCountDown: endsAtUtcMs != null,
          when: endsAtUtcMs ?? startedAtUtcMs,
        ),
      ),
    );
  });

  @override
  Future<void> cancelOngoing() => _guard(() => _plugin.cancel(id: _ongoingId));

  @override
  Future<void> schedulePhaseEnd(int atUtcMs, String title, String body) =>
      _guard(() async {
        if (!_android) return; // Windows: the running app alerts itself.
        await _plugin.zonedSchedule(
          id: _scheduledId,
          scheduledDate: tz.TZDateTime.fromMillisecondsSinceEpoch(
            tz.UTC,
            atUtcMs,
          ),
          notificationDetails: _alertDetails,
          // Inexact needs no special permission; Android may deliver it a
          // little late in deep sleep, the in-app alarm stays exact.
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: title,
          body: body,
        );
      });

  @override
  Future<void> cancelPhaseEnd() =>
      _guard(() => _plugin.cancel(id: _scheduledId));
}

/// SNOOZE while the app is closed (Android runs this in a background
/// isolate). DONE opens the app instead, which marks the item.
@pragma('vm:entry-point')
Future<void> onBackgroundResponse(NotificationResponse r) async {
  if (r.actionId != kActionSnooze) return;
  try {
    tzdata.initializeTimeZones();
    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    await LocalNotificationService.snooze(plugin, r);
  } catch (e) {
    debugPrint('[notify] background snooze failed: $e');
  }
}
