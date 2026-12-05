import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/phone.dart';

enum ControlEventType {
  /// Notifications on the phone changed.
  activeChanged,

  /// The held list changed.
  heldChanged,

  /// Access, Study mode or blocking state changed.
  statusChanged,

  /// A notification asked the app to open a screen (see takeLaunchRoute).
  route,

  /// Blocking ended while the app was open: show an in-app banner.
  heldSummary,
}

class ControlEvent {
  const ControlEvent(this.type, [this.count = 0]);

  final ControlEventType type;

  /// For [ControlEventType.heldSummary]: how many were held.
  final int count;
}

/// Controls other apps' notifications through Android's notification listener.
/// The blocking itself runs natively, so it works while this app is closed.
abstract class NotificationControl {
  Stream<ControlEvent> get events;

  Future<ControlStatus> status();
  Future<void> openAccessSettings();

  /// Opens Android's App info page for this app (where "Allow restricted
  /// settings" lives on Android 13+ when the app was installed from a file).
  Future<void> openAppInfo();
  Future<void> setStudyMode(bool on);
  Future<void> setBlocked(Set<String> packages);

  /// When automatic (focus) blocking should run; empty to stop it.
  Future<void> setFocusWindows(List<TimeWindow> windows);

  Future<List<AppInfo>> installedApps();
  Future<Uint8List?> appIcon(String packageName);
  Future<List<PhoneNotification>> activeNotifications();
  Future<List<PhoneNotification>> heldNotifications();

  /// Opens what the notification points to. Returns false if it couldn't.
  Future<bool> openActive(String key);
  Future<bool> openHeld(String id);
  Future<void> dismiss(String key);
  Future<void> dismissAll();
  Future<void> deleteHeld(String id);
  Future<void> clearHeld();

  /// Notifications blocked per day (local midnight → count).
  Future<Map<DateTime, int>> blockedCountsByDay();

  /// A screen a notification asked to open (e.g. "held"), consumed once.
  Future<String?> takeLaunchRoute();
}

class MethodChannelNotificationControl implements NotificationControl {
  static const _methods = MethodChannel('study_pomodoro/control');
  static const _eventChannel = EventChannel('study_pomodoro/control_events');

  Stream<ControlEvent>? _events;

  @override
  Stream<ControlEvent> get events => _events ??= _eventChannel
      .receiveBroadcastStream()
      .map(_parseEvent)
      .where((e) => e != null)
      .cast<ControlEvent>()
      .handleError((Object e) => debugPrint('Control events: $e'));

  static ControlEvent? _parseEvent(Object? raw) {
    if (raw is! Map) return null;
    return switch (raw['type']) {
      'active' => const ControlEvent(ControlEventType.activeChanged),
      'held' => const ControlEvent(ControlEventType.heldChanged),
      'status' => const ControlEvent(ControlEventType.statusChanged),
      'route' => const ControlEvent(ControlEventType.route),
      'held_summary' => ControlEvent(
          ControlEventType.heldSummary, (raw['count'] as num?)?.toInt() ?? 0),
      _ => null,
    };
  }

  Future<T?> _call<T>(String method, [Object? args]) async {
    try {
      return await _methods.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      debugPrint('Control.$method failed: ${e.message}');
      return null;
    } on MissingPluginException {
      return null; // Not on Android (e.g. widget tests).
    }
  }

  @override
  Future<ControlStatus> status() async =>
      ControlStatus.fromMap(await _call<Map<Object?, Object?>>('status'));

  @override
  Future<void> openAccessSettings() => _call<void>('openAccessSettings');

  @override
  Future<void> openAppInfo() => _call<void>('openAppInfo');

  @override
  Future<void> setStudyMode(bool on) => _call<void>('setStudyMode', on);

  @override
  Future<void> setBlocked(Set<String> packages) =>
      _call<void>('setBlocked', packages.toList());

  @override
  Future<void> setFocusWindows(List<TimeWindow> windows) =>
      _call<void>('setFocusWindows', [
        for (final w in windows)
          [w.start.millisecondsSinceEpoch, w.end.millisecondsSinceEpoch],
      ]);

  @override
  Future<List<AppInfo>> installedApps() async {
    final raw = await _call<List<Object?>>('installedApps') ?? const [];
    return [
      for (final item in raw)
        if (item is Map && item['package'] is String)
          AppInfo(
            packageName: item['package'] as String,
            name: item['name'] as String? ?? item['package'] as String,
          ),
    ];
  }

  @override
  Future<Uint8List?> appIcon(String packageName) =>
      _call<Uint8List>('appIcon', packageName);

  @override
  Future<List<PhoneNotification>> activeNotifications() =>
      _notifications('activeNotifications');

  @override
  Future<List<PhoneNotification>> heldNotifications() =>
      _notifications('heldNotifications');

  Future<List<PhoneNotification>> _notifications(String method) async {
    final raw = await _call<List<Object?>>(method) ?? const [];
    return [
      for (final item in raw)
        if (PhoneNotification.fromMap(item) case final PhoneNotification n) n,
    ];
  }

  @override
  Future<bool> openActive(String key) async =>
      await _call<bool>('openActive', key) ?? false;

  @override
  Future<bool> openHeld(String id) async =>
      await _call<bool>('openHeld', id) ?? false;

  @override
  Future<void> dismiss(String key) => _call<void>('dismiss', key);

  @override
  Future<void> dismissAll() => _call<void>('dismissAll');

  @override
  Future<void> deleteHeld(String id) => _call<void>('deleteHeld', id);

  @override
  Future<void> clearHeld() => _call<void>('clearHeld');

  @override
  Future<Map<DateTime, int>> blockedCountsByDay() async {
    final raw = await _call<Map<Object?, Object?>>('blockedCounts') ?? const {};
    final out = <DateTime, int>{};
    raw.forEach((key, value) {
      final day = DateTime.tryParse('$key');
      if (day != null && value is num) {
        out[DateTime(day.year, day.month, day.day)] = value.toInt();
      }
    });
    return out;
  }

  @override
  Future<String?> takeLaunchRoute() => _call<String>('takeLaunchRoute');
}
