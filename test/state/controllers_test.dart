import 'package:flutter_test/flutter_test.dart';
import 'package:study_pomodoro/data/app_repository.dart';
import 'package:study_pomodoro/models/phase.dart';
import 'package:study_pomodoro/models/phone.dart';
import 'package:study_pomodoro/models/timer_settings.dart';
import 'package:study_pomodoro/models/timer_state.dart';
import 'package:study_pomodoro/services/notification_control.dart';
import 'package:study_pomodoro/services/timer_alerts.dart';
import 'package:study_pomodoro/state/history_controller.dart';
import 'package:study_pomodoro/state/inbox_controller.dart';
import 'package:study_pomodoro/state/settings_controller.dart';
import 'package:study_pomodoro/state/study_controller.dart';
import 'package:study_pomodoro/state/timer_controller.dart';

import '../support/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DateTime now;
  late AppRepository repo;
  late FakeAlerts alerts;
  late FakeControl control;
  late FakeNoise noise;
  late FakeAwake awake;
  late SettingsController settings;
  late HistoryController history;
  late StudyController study;
  late TimerController timer;

  setUp(() {
    now = DateTime(2026, 12, 1, 9);
    repo = memoryRepository();
    alerts = FakeAlerts();
    control = FakeControl();
    noise = FakeNoise();
    awake = FakeAwake();
    settings = SettingsController(repo, const TimerSettings());
    history = HistoryController(repo, const []);
    study = StudyController(repo, const [], const []);
    timer = TimerController(
      repo: repo,
      settings: settings,
      history: history,
      study: study,
      alerts: alerts,
      control: control,
      noise: noise,
      screenAwake: awake,
      initialState: TimerState.initial(settings.value),
      clock: () => now,
    );
  });

  tearDown(() => timer.dispose());

  group('TimerController', () {
    test('start schedules the alarm and blocking for the focus session', () async {
      await timer.start();
      expect(timer.state.isRunning, isTrue);
      expect(alerts.syncedStates.last.isRunning, isTrue);
      expect(alerts.syncedPlans.last.single.at,
          now.add(const Duration(minutes: 25)));
      expect(control.lastWindows,
          [TimeWindow(now, now.add(const Duration(minutes: 25)))]);
    });

    test('when time is up the session is saved and the task gets a pomodoro',
        () async {
      final task = await study.addTask('Chapter 3');
      await timer.select(taskId: task.id);
      await timer.start();
      now = now.add(const Duration(minutes: 26));
      await timer.resync();

      final session = history.sessions.single;
      expect(session.completed, isTrue);
      expect(session.taskId, task.id);
      expect(study.taskById(task.id)!.completedPomodoros, 1);
      expect(timer.state.phase, Phase.shortBreak);
      expect(control.lastWindows, isEmpty);
    });

    test('pausing stops blocking, noise and keep-screen-on', () async {
      await settings.update(
          (s) => s.copyWith(noise: NoiseType.brown, keepScreenOn: true));
      await timer.start();
      expect(noise.playing, NoiseType.brown);
      expect(awake.on, isTrue);

      now = now.add(const Duration(minutes: 5));
      await timer.pause();
      expect(control.lastWindows, isEmpty);
      expect(noise.playing, NoiseType.off);
      expect(awake.on, isFalse);
    });

    test('with automatic blocking off, focus does not block', () async {
      await settings.update((s) => s.copyWith(blockDuringFocus: false));
      await timer.start();
      expect(control.lastWindows, isEmpty);
    });

    test('notification buttons control the timer', () async {
      await timer.handleAction(TimerAction.start);
      expect(timer.state.isRunning, isTrue);
      await timer.handleAction(TimerAction.pause);
      expect(timer.state.isPaused, isTrue);
      await timer.handleAction(TimerAction.resume);
      expect(timer.state.isRunning, isTrue);
      now = now.add(const Duration(minutes: 3));
      await timer.handleAction(TimerAction.skip);
      expect(timer.state.phase, Phase.shortBreak);
      expect(history.sessions.single.completed, isFalse);
    });

    test('a button that launched the app is handled on start-up', () async {
      alerts.launchAction = TimerAction.start;
      await timer.init();
      expect(timer.state.isRunning, isTrue);
    });

    test('the timer state is saved', () async {
      await timer.start();
      final saved = await repo.loadTimerState();
      expect(saved!.isRunning, isTrue);
      expect(saved.endAt, now.add(const Duration(minutes: 25)));
    });

    test('changing settings while stopped updates the timer', () async {
      await timer.init();
      await settings.update((s) => s.copyWith(focusMinutes: 50));
      expect(timer.remaining, const Duration(minutes: 50));
    });

    test('deleting the selected task clears it from the timer', () async {
      await timer.init();
      final task = await study.addTask('Essay');
      await timer.select(taskId: task.id);
      await study.deleteTask(task.id);
      expect(timer.state.taskId, isNull);
    });
  });

  group('InboxController', () {
    late InboxController inbox;

    setUp(() => inbox = InboxController(control));
    tearDown(() => inbox.dispose());

    test('loads status and both lists', () async {
      control.active = [notification('a1')];
      control.held = [notification('h1'), notification('h2')];
      await inbox.init();
      expect(inbox.status.accessGranted, isTrue);
      expect(inbox.active, hasLength(1));
      expect(inbox.held, hasLength(2));
    });

    test('blocking and unblocking an app', () async {
      await inbox.init();
      await inbox.setBlocked('com.chat', true);
      expect(control.blocked, {'com.chat'});
      expect(inbox.isBlocked('com.chat'), isTrue);
      await inbox.setBlocked('com.chat', false);
      expect(inbox.isBlocked('com.chat'), isFalse);
    });

    test('the Study mode switch', () async {
      await inbox.init();
      await inbox.setStudyMode(true);
      expect(control.studyMode, isTrue);
      expect(inbox.status.studyMode, isTrue);
    });

    test('a held summary and a launch route are each offered once', () async {
      control.launchRoute = 'held';
      await inbox.init();
      expect(inbox.takePendingRoute(), 'held');
      expect(inbox.takePendingRoute(), isNull);

      control.emit(const ControlEvent(ControlEventType.heldSummary, 3));
      await Future<void>.delayed(Duration.zero);
      expect(inbox.takeSummary(), 3);
      expect(inbox.takeSummary(), isNull);
    });

    test('without access, no phone notifications are listed', () async {
      control.accessGranted = false;
      control.active = [notification('a1')];
      await inbox.init();
      expect(inbox.active, isEmpty);
    });

    test('blocked counts add up over the last days', () async {
      final today = DateTime.now();
      control.blockedCounts = {
        DateTime(today.year, today.month, today.day): 4,
        DateTime(today.year, today.month, today.day - 2): 3,
        DateTime(today.year, today.month, today.day - 10): 9,
      };
      await inbox.init();
      expect(inbox.blockedOn(today), 4);
      expect(inbox.blockedInLastDays(today, 7), 7);
    });
  });
}
