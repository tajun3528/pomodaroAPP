import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:study_pomodoro/core/pomodoro_engine.dart';
import 'package:study_pomodoro/data/app_repository.dart';
import 'package:study_pomodoro/data/local_store.dart';
import 'package:study_pomodoro/models/phone.dart';
import 'package:study_pomodoro/models/timer_settings.dart';
import 'package:study_pomodoro/models/timer_state.dart';
import 'package:study_pomodoro/services/focus_aids.dart';
import 'package:study_pomodoro/services/notification_control.dart';
import 'package:study_pomodoro/services/timer_alerts.dart';

/// A LocalStore that keeps documents in memory (no file I/O, which doesn't
/// run inside widget tests' fake async zone).
class MemoryStore extends LocalStore {
  MemoryStore() : super(Directory.systemTemp);

  final Map<String, String> files = {};

  @override
  Future<Object?> read(String name) async {
    final text = files[name];
    return text == null ? null : jsonDecode(text);
  }

  @override
  Future<void> write(String name, Object? value) async {
    files[name] = jsonEncode(value);
  }
}

AppRepository memoryRepository() => AppRepository(MemoryStore());

class FakeAlerts implements TimerAlerts {
  final syncedStates = <TimerState>[];
  final syncedPlans = <List<PlannedBoundary>>[];
  final previews = <AlarmSound>[];
  bool enabled = true;
  int permissionRequests = 0;
  String? launchAction;
  void Function(String action)? onAction;

  @override
  Future<void> init(void Function(String action) onAction) async {
    this.onAction = onAction;
  }

  @override
  String? takeLaunchAction() {
    final a = launchAction;
    launchAction = null;
    return a;
  }

  @override
  Future<bool> areEnabled() async => enabled;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    enabled = true;
    return true;
  }

  @override
  Future<bool> canScheduleExact() async => true;

  @override
  Future<void> openExactAlarmSettings() async {}

  @override
  Future<void> sync({
    required TimerState state,
    required TimerSettings settings,
    required List<PlannedBoundary> plan,
    String? subjectName,
  }) async {
    syncedStates.add(state);
    syncedPlans.add(plan);
  }

  @override
  Future<void> preview(AlarmSound sound) async => previews.add(sound);
}

class FakeControl implements NotificationControl {
  final _events = StreamController<ControlEvent>.broadcast();

  bool accessGranted = true;
  bool studyMode = false;
  Set<String> blocked = {};
  List<PhoneNotification> active = [];
  List<PhoneNotification> held = [];
  List<AppInfo> apps = [];
  Map<DateTime, int> blockedCounts = {};
  final windowUpdates = <List<TimeWindow>>[];
  final dismissed = <String>[];
  final deletedHeld = <String>[];
  final opened = <String>[];
  String? launchRoute;

  List<TimeWindow> get lastWindows =>
      windowUpdates.isEmpty ? const [] : windowUpdates.last;

  void emit(ControlEvent e) => _events.add(e);

  @override
  Stream<ControlEvent> get events => _events.stream;

  @override
  Future<ControlStatus> status() async => ControlStatus(
        accessGranted: accessGranted,
        listenerConnected: accessGranted,
        studyMode: studyMode,
        blockingNow: studyMode,
        heldCount: held.length,
        blocked: {...blocked},
      );

  @override
  Future<void> openAccessSettings() async {}

  @override
  Future<void> openAppInfo() async {}

  @override
  Future<void> setStudyMode(bool on) async => studyMode = on;

  @override
  Future<void> setBlocked(Set<String> packages) async => blocked = {...packages};

  @override
  Future<void> setFocusWindows(List<TimeWindow> windows) async =>
      windowUpdates.add([...windows]);

  @override
  Future<List<AppInfo>> installedApps() async => apps;

  @override
  Future<Uint8List?> appIcon(String packageName) async => null;

  @override
  Future<List<PhoneNotification>> activeNotifications() async => [...active];

  @override
  Future<List<PhoneNotification>> heldNotifications() async => [...held];

  @override
  Future<bool> openActive(String key) async {
    opened.add(key);
    return true;
  }

  @override
  Future<bool> openHeld(String id) async {
    opened.add(id);
    held.removeWhere((n) => n.id == id);
    return true;
  }

  @override
  Future<void> dismiss(String key) async {
    dismissed.add(key);
    active.removeWhere((n) => n.id == key);
  }

  @override
  Future<void> dismissAll() async {
    dismissed.addAll(active.where((n) => n.clearable).map((n) => n.id));
    active.removeWhere((n) => n.clearable);
  }

  @override
  Future<void> deleteHeld(String id) async {
    deletedHeld.add(id);
    held.removeWhere((n) => n.id == id);
  }

  @override
  Future<void> clearHeld() async => held.clear();

  @override
  Future<Map<DateTime, int>> blockedCountsByDay() async => blockedCounts;

  @override
  Future<String?> takeLaunchRoute() async {
    final r = launchRoute;
    launchRoute = null;
    return r;
  }
}

class FakeNoise implements NoisePlayer {
  NoiseType playing = NoiseType.off;
  double volume = 0;

  @override
  Future<void> play(NoiseType type, double volume) async {
    playing = type;
    this.volume = volume;
  }

  @override
  Future<void> stop() async => playing = NoiseType.off;
}

class FakeAwake implements ScreenAwake {
  bool on = false;

  @override
  Future<void> set(bool on) async => this.on = on;
}

PhoneNotification notification(
  String id, {
  String pkg = 'com.chat',
  String app = 'Chat',
  String title = 'Sam',
  String text = 'Are you coming tonight?',
  bool clearable = true,
}) =>
    PhoneNotification(
      id: id,
      packageName: pkg,
      appName: app,
      title: title,
      text: text,
      postedAt: DateTime(2026, 12, 1, 9),
      clearable: clearable,
    );
