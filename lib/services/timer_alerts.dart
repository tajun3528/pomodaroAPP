import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../core/formatting.dart';
import '../core/pomodoro_engine.dart';
import '../models/phase.dart';
import '../models/timer_settings.dart';
import '../models/timer_state.dart';

/// Ids of the buttons on timer notifications.
abstract final class TimerAction {
  static const pause = 'pause';
  static const resume = 'resume';
  static const skip = 'skip';
  static const start = 'start';
  static const reset = 'reset';
}

/// The timer's own notifications: the live countdown and the end-of-session
/// alarms, which Android fires on time even if the app is closed.
abstract class TimerAlerts {
  /// [onAction] receives a [TimerAction] id when a notification button is tapped.
  Future<void> init(void Function(String action) onAction);

  /// The button that launched the app, if any (consumed once).
  String? takeLaunchAction();

  Future<bool> areEnabled();
  Future<bool> requestPermission();
  Future<bool> canScheduleExact();
  Future<void> openExactAlarmSettings();

  /// Replaces whatever was shown or scheduled with what [state] needs now.
  Future<void> sync({
    required TimerState state,
    required TimerSettings settings,
    required List<PlannedBoundary> plan,
    String? subjectName,
  });

  /// Plays [sound] once through the real alarm channel.
  Future<void> preview(AlarmSound sound);
}

class LocalTimerAlerts implements TimerAlerts {
  final _plugin = FlutterLocalNotificationsPlugin();
  String? _launchAction;

  static const _liveId = 1;
  static const _previewId = 99;
  static const _boundaryBaseId = 100;
  static const _maxBoundaries = 12;
  static const _icon = 'ic_stat_timer';
  static const _liveChannel = 'timer_live';
  static final _vibration = Int64List.fromList([0, 400, 200, 400]);

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  static String _alarmChannel(AlarmSound s) => 'alarm_${s.name}';

  @override
  Future<void> init(void Function(String action) onAction) async {
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(_icon),
      ),
      onDidReceiveNotificationResponse: (response) {
        final action = response.actionId;
        if (action != null && action.isNotEmpty) onAction(action);
      },
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    final action = launch?.notificationResponse?.actionId;
    if ((launch?.didNotificationLaunchApp ?? false) &&
        action != null &&
        action.isNotEmpty) {
      _launchAction = action;
    }
    await _createChannels();
  }

  Future<void> _createChannels() async {
    final android = _android;
    if (android == null) return;
    await android.createNotificationChannel(const AndroidNotificationChannel(
      _liveChannel,
      'Timer countdown',
      description: 'Shows the time left while a session runs.',
      importance: Importance.low,
      playSound: false,
      enableVibration: false,
      showBadge: false,
    ));
    for (final sound in AlarmSound.values) {
      await android.createNotificationChannel(AndroidNotificationChannel(
        _alarmChannel(sound),
        'Session end alarm (${sound.label})',
        description: 'Rings when a focus session or break ends.',
        importance: Importance.max,
        sound: RawResourceAndroidNotificationSound(sound.resource),
        audioAttributesUsage: AudioAttributesUsage.alarm,
        vibrationPattern: _vibration,
      ));
    }
  }

  @override
  String? takeLaunchAction() {
    final a = _launchAction;
    _launchAction = null;
    return a;
  }

  @override
  Future<bool> areEnabled() async =>
      await _android?.areNotificationsEnabled() ?? false;

  @override
  Future<bool> requestPermission() async =>
      await _android?.requestNotificationsPermission() ?? false;

  @override
  Future<bool> canScheduleExact() async =>
      await _android?.canScheduleExactNotifications() ?? true;

  @override
  Future<void> openExactAlarmSettings() async =>
      _android?.requestExactAlarmsPermission();

  @override
  Future<void> sync({
    required TimerState state,
    required TimerSettings settings,
    required List<PlannedBoundary> plan,
    String? subjectName,
  }) async {
    for (var i = 0; i < _maxBoundaries; i++) {
      await _plugin.cancel(id: _boundaryBaseId + i);
    }
    final now = DateTime.now();
    final label =
        state.phase == Phase.focus && subjectName != null ? ' · $subjectName' : '';
    switch (state.status) {
      case TimerStatus.running:
        await _showRunning(state, label, now);
      case TimerStatus.paused:
        await _showPaused(state, label);
      case TimerStatus.idle:
        await _plugin.cancel(id: _liveId);
    }
    final exact = await canScheduleExact();
    var i = 0;
    for (final b in plan) {
      if (i >= _maxBoundaries) break;
      if (!b.at.isAfter(now.add(const Duration(milliseconds: 300)))) continue;
      await _scheduleBoundary(_boundaryBaseId + i++, b, settings, exact);
    }
  }

  Future<void> _showRunning(TimerState state, String label, DateTime now) {
    final endAt = state.endAt!;
    final left = endAt.difference(now).inMilliseconds;
    return _plugin.show(
      id: _liveId,
      title: '${state.phase.label}$label',
      body: 'Ends at ${formatClock(endAt)}',
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _liveChannel,
          'Timer countdown',
          icon: _icon,
          color: phaseColor(state.phase),
          importance: Importance.low,
          priority: Priority.low,
          ongoing: true,
          autoCancel: false,
          onlyAlertOnce: true,
          silent: true,
          requestPromotedOngoing: true,
          category: AndroidNotificationCategory.stopwatch,
          visibility: NotificationVisibility.public,
          showWhen: true,
          when: endAt.millisecondsSinceEpoch,
          usesChronometer: true,
          chronometerCountDown: true,
          timeoutAfter: left > 0 ? left : null,
          actions: const [
            AndroidNotificationAction(TimerAction.pause, 'Pause',
                showsUserInterface: true),
            AndroidNotificationAction(TimerAction.skip, 'Skip',
                showsUserInterface: true),
          ],
        ),
      ),
    );
  }

  Future<void> _showPaused(TimerState state, String label) {
    return _plugin.show(
      id: _liveId,
      title: 'Paused · ${state.phase.label}$label',
      body: '${formatCountdown(state.remaining)} left',
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _liveChannel,
          'Timer countdown',
          icon: _icon,
          color: phaseColor(state.phase),
          importance: Importance.low,
          priority: Priority.low,
          onlyAlertOnce: true,
          silent: true,
          autoCancel: false,
          showWhen: false,
          category: AndroidNotificationCategory.stopwatch,
          visibility: NotificationVisibility.public,
          actions: const [
            AndroidNotificationAction(TimerAction.resume, 'Resume',
                showsUserInterface: true),
            AndroidNotificationAction(TimerAction.reset, 'Reset',
                showsUserInterface: true),
          ],
        ),
      ),
    );
  }

  Future<void> _scheduleBoundary(
      int id, PlannedBoundary b, TimerSettings settings, bool exact) async {
    final title = switch (b.ending) {
      Phase.focus => 'Focus session complete 🍅',
      Phase.shortBreak => 'Break is over',
      Phase.longBreak => 'Long break is over',
    };
    final auto = b.nextAutoStarts && b.nextEndsAt != null;
    final body = auto
        ? '${b.next.label} started · ends at ${formatClock(b.nextEndsAt!)}'
        : b.next == Phase.focus
            ? 'Tap Start focus when you are ready.'
            : 'Time for a ${b.next.label.toLowerCase()}. Tap Start break.';
    final sound = settings.alarmSound;
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: tz.TZDateTime.from(b.at.toUtc(), tz.UTC),
      androidScheduleMode: exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _alarmChannel(sound),
          'Session end alarm (${sound.label})',
          icon: _icon,
          color: phaseColor(auto ? b.next : b.ending),
          importance: Importance.max,
          priority: Priority.max,
          sound: RawResourceAndroidNotificationSound(sound.resource),
          audioAttributesUsage: AudioAttributesUsage.alarm,
          vibrationPattern: _vibration,
          category: AndroidNotificationCategory.alarm,
          visibility: NotificationVisibility.public,
          // When the next phase starts by itself, this notification also
          // becomes its live countdown.
          ongoing: auto,
          autoCancel: !auto,
          showWhen: true,
          when: auto ? b.nextEndsAt!.millisecondsSinceEpoch : null,
          usesChronometer: auto,
          chronometerCountDown: auto,
          timeoutAfter:
              auto ? b.nextEndsAt!.difference(b.at).inMilliseconds : null,
          actions: auto
              ? const [
                  AndroidNotificationAction(TimerAction.pause, 'Pause',
                      showsUserInterface: true),
                  AndroidNotificationAction(TimerAction.skip, 'Skip',
                      showsUserInterface: true),
                ]
              : [
                  AndroidNotificationAction(
                    TimerAction.start,
                    b.next == Phase.focus ? 'Start focus' : 'Start break',
                    showsUserInterface: true,
                  ),
                ],
        ),
      ),
    );
  }

  @override
  Future<void> preview(AlarmSound sound) async {
    try {
      await _plugin.show(
        id: _previewId,
        title: 'Sound preview',
        body: sound.label,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _alarmChannel(sound),
            'Session end alarm (${sound.label})',
            icon: _icon,
            importance: Importance.max,
            priority: Priority.max,
            sound: RawResourceAndroidNotificationSound(sound.resource),
            audioAttributesUsage: AudioAttributesUsage.alarm,
            timeoutAfter: 6000,
          ),
        ),
      );
    } catch (e) {
      debugPrint('Sound preview failed: $e');
    }
  }
}
