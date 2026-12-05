import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../core/stats_calculator.dart';
import '../models/phone.dart';
import '../services/notification_control.dart';

/// State for the Inbox and Blocked apps screens and the Study mode switch.
class InboxController extends ChangeNotifier with WidgetsBindingObserver {
  InboxController(this.control);

  final NotificationControl control;

  ControlStatus _status = const ControlStatus();
  List<PhoneNotification> _active = const [];
  List<PhoneNotification> _held = const [];
  Map<DateTime, int> _blockedByDay = const {};
  List<AppInfo>? _apps;
  bool _loadingApps = false;
  String? _pendingRoute;
  int? _summaryCount;
  bool _initialized = false;
  bool _reloadingActive = false;
  bool _activeDirty = false;
  final Map<String, Future<Uint8List?>> _icons = {};
  StreamSubscription<ControlEvent>? _events;

  ControlStatus get status => _status;
  List<PhoneNotification> get active => _active;
  List<PhoneNotification> get held => _held;
  List<AppInfo>? get apps => _apps;
  bool get loadingApps => _loadingApps;
  bool isBlocked(String packageName) => _status.blocked.contains(packageName);

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    WidgetsBinding.instance.addObserver(this);
    _events = control.events.listen(_onEvent);
    await refresh();
    await _checkRoute();
  }

  @override
  void dispose() {
    if (_initialized) WidgetsBinding.instance.removeObserver(this);
    _events?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Access may have been granted in Android settings meanwhile.
    if (state == AppLifecycleState.resumed) refresh();
  }

  Future<void> refresh() async {
    _status = await control.status();
    _held = await control.heldNotifications();
    _active = _status.accessGranted
        ? await control.activeNotifications()
        : const <PhoneNotification>[];
    _blockedByDay = await control.blockedCountsByDay();
    notifyListeners();
  }

  void _onEvent(ControlEvent e) {
    switch (e.type) {
      case ControlEventType.activeChanged:
        _reloadActive();
      case ControlEventType.heldChanged:
        _reloadHeld();
      case ControlEventType.statusChanged:
        refresh();
      case ControlEventType.route:
        _checkRoute();
      case ControlEventType.heldSummary:
        _summaryCount = e.count;
        notifyListeners();
    }
  }

  /// Coalesces bursts of "notifications changed" events.
  Future<void> _reloadActive() async {
    if (_reloadingActive) {
      _activeDirty = true;
      return;
    }
    _reloadingActive = true;
    try {
      while (true) {
        _activeDirty = false;
        _active = await control.activeNotifications();
        notifyListeners();
        if (!_activeDirty) break;
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
    } finally {
      _reloadingActive = false;
    }
  }

  Future<void> _reloadHeld() async {
    _held = await control.heldNotifications();
    _status = await control.status();
    _blockedByDay = await control.blockedCountsByDay();
    notifyListeners();
  }

  Future<void> _checkRoute() async {
    final route = await control.takeLaunchRoute();
    if (route != null) {
      _pendingRoute = route;
      notifyListeners();
    }
  }

  /// A screen a notification asked to open ("held"), consumed once.
  String? takePendingRoute() {
    final r = _pendingRoute;
    _pendingRoute = null;
    return r;
  }

  /// How many notifications were held when blocking just ended while the
  /// app was open, consumed once.
  int? takeSummary() {
    final c = _summaryCount;
    _summaryCount = null;
    return c;
  }

  // --- Blocking -------------------------------------------------------------

  Future<void> setStudyMode(bool on) async {
    _status = _status.copyWith(studyMode: on);
    notifyListeners();
    await control.setStudyMode(on);
    await refresh();
  }

  Future<void> setBlocked(String packageName, bool blocked) {
    final next = {..._status.blocked};
    blocked ? next.add(packageName) : next.remove(packageName);
    return setBlockedSet(next);
  }

  Future<void> setBlockedSet(Set<String> packages) async {
    _status = _status.copyWith(blocked: packages);
    notifyListeners();
    await control.setBlocked(packages);
    _status = await control.status();
    notifyListeners();
  }

  Future<void> openAccessSettings() => control.openAccessSettings();

  Future<void> openAppInfo() => control.openAppInfo();

  /// Safe to call from initState: it only notifies after loading finishes.
  Future<void> loadApps({bool force = false}) async {
    if (_loadingApps || (_apps != null && !force)) return;
    _loadingApps = true;
    try {
      _apps = await control.installedApps();
    } finally {
      _loadingApps = false;
      notifyListeners();
    }
  }

  Future<Uint8List?> icon(String packageName) =>
      _icons.putIfAbsent(packageName, () => control.appIcon(packageName));

  // --- Inbox actions ----------------------------------------------------------

  Future<bool> openActive(PhoneNotification n) => control.openActive(n.id);

  Future<bool> openHeld(PhoneNotification n) async {
    final ok = await control.openHeld(n.id);
    await _reloadHeld();
    return ok;
  }

  Future<void> dismiss(PhoneNotification n) async {
    _active = _active.where((x) => x.id != n.id).toList();
    notifyListeners();
    await control.dismiss(n.id);
  }

  Future<void> dismissAll() async {
    _active = _active.where((x) => !x.clearable).toList();
    notifyListeners();
    await control.dismissAll();
  }

  Future<void> deleteHeld(PhoneNotification n) async {
    _held = _held.where((x) => x.id != n.id).toList();
    notifyListeners();
    await control.deleteHeld(n.id);
    await _reloadHeld();
  }

  Future<void> clearHeld() async {
    _held = const [];
    notifyListeners();
    await control.clearHeld();
    await _reloadHeld();
  }

  // --- Stats ------------------------------------------------------------------

  int blockedOn(DateTime day) =>
      _blockedByDay[StatsCalculator.dayOf(day)] ?? 0;

  /// Blocked notifications over the [days] days ending today.
  int blockedInLastDays(DateTime now, int days) {
    final today = StatsCalculator.dayOf(now);
    var total = 0;
    for (var i = 0; i < days; i++) {
      total += blockedOn(DateTime(today.year, today.month, today.day - i));
    }
    return total;
  }
}
