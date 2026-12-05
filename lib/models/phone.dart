/// A notification from another app, either currently on the phone ("active")
/// or held back while you studied.
class PhoneNotification {
  const PhoneNotification({
    required this.id,
    required this.packageName,
    required this.appName,
    required this.title,
    required this.text,
    required this.postedAt,
    this.clearable = true,
    this.canOpenExact = true,
  });

  /// The system key for active notifications; the held-item id for held ones.
  final String id;
  final String packageName;
  final String appName;
  final String title;
  final String text;
  final DateTime postedAt;

  /// Active only: false for notifications that can't be swiped away.
  final bool clearable;

  /// Held only: whether "Open" can still jump to the exact chat/post (the
  /// original tap action is kept in memory until this app restarts).
  final bool canOpenExact;

  static PhoneNotification? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'] as String?;
    final pkg = raw['package'] as String?;
    if (id == null || pkg == null) return null;
    return PhoneNotification(
      id: id,
      packageName: pkg,
      appName: raw['appName'] as String? ?? pkg,
      title: raw['title'] as String? ?? '',
      text: raw['text'] as String? ?? '',
      postedAt: DateTime.fromMillisecondsSinceEpoch(
          (raw['postedAt'] as num?)?.toInt() ?? 0),
      clearable: raw['clearable'] as bool? ?? true,
      canOpenExact: raw['canOpen'] as bool? ?? false,
    );
  }
}

/// An app that can be blocked.
class AppInfo {
  const AppInfo({required this.packageName, required this.name});

  final String packageName;
  final String name;
}

/// A period during which focus runs (used to block notifications).
class TimeWindow {
  const TimeWindow(this.start, this.end);

  final DateTime start;
  final DateTime end;

  @override
  bool operator ==(Object other) =>
      other is TimeWindow && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'TimeWindow($start → $end)';
}

/// The notification-control state reported by the Android side.
class ControlStatus {
  const ControlStatus({
    this.accessGranted = false,
    this.listenerConnected = false,
    this.studyMode = false,
    this.blockingNow = false,
    this.heldCount = 0,
    this.blocked = const {},
  });

  /// The user turned on "Notification access" for this app.
  final bool accessGranted;

  /// Android has connected the notification listener.
  final bool listenerConnected;
  final bool studyMode;
  final bool blockingNow;
  final int heldCount;
  final Set<String> blocked;

  ControlStatus copyWith({bool? studyMode, Set<String>? blocked}) =>
      ControlStatus(
        accessGranted: accessGranted,
        listenerConnected: listenerConnected,
        studyMode: studyMode ?? this.studyMode,
        blockingNow: blockingNow,
        heldCount: heldCount,
        blocked: blocked ?? this.blocked,
      );

  static ControlStatus fromMap(Object? raw) {
    if (raw is! Map) return const ControlStatus();
    return ControlStatus(
      accessGranted: raw['accessGranted'] as bool? ?? false,
      listenerConnected: raw['listenerConnected'] as bool? ?? false,
      studyMode: raw['studyMode'] as bool? ?? false,
      blockingNow: raw['blockingNow'] as bool? ?? false,
      heldCount: (raw['heldCount'] as num?)?.toInt() ?? 0,
      blocked: {...?(raw['blocked'] as List?)?.whereType<String>()},
    );
  }
}
