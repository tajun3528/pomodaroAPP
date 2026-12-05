import 'dart:async';

import 'package:flutter/material.dart';

import 'app.dart';
import 'data/app_repository.dart';
import 'data/local_store.dart';
import 'models/timer_state.dart';
import 'services/focus_aids.dart';
import 'services/notification_control.dart';
import 'services/timer_alerts.dart';
import 'state/history_controller.dart';
import 'state/inbox_controller.dart';
import 'state/settings_controller.dart';
import 'state/study_controller.dart';
import 'state/timer_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final repo = AppRepository(await LocalStore.open());
  final settings = SettingsController(repo, await repo.loadSettings());
  final history = HistoryController(repo, await repo.loadSessions());
  final study = StudyController(
      repo, await repo.loadSubjects(), await repo.loadTasks());
  final alerts = LocalTimerAlerts();
  final control = MethodChannelNotificationControl();
  final timer = TimerController(
    repo: repo,
    settings: settings,
    history: history,
    study: study,
    alerts: alerts,
    control: control,
    noise: AudioNoisePlayer(),
    screenAwake: WakelockScreenAwake(),
    initialState:
        await repo.loadTimerState() ?? TimerState.initial(settings.value),
  );
  final inbox = InboxController(control);

  runApp(StudyPomodoroApp(
    settings: settings,
    history: history,
    study: study,
    timer: timer,
    inbox: inbox,
    alerts: alerts,
  ));

  // Catch up with anything that happened while the app was closed.
  unawaited(timer.init());
  unawaited(inbox.init());
}
