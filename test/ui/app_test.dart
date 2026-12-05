import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_pomodoro/app.dart';
import 'package:study_pomodoro/models/phone.dart';
import 'package:study_pomodoro/models/study.dart';
import 'package:study_pomodoro/models/timer_settings.dart';
import 'package:study_pomodoro/models/timer_state.dart';
import 'package:study_pomodoro/state/history_controller.dart';
import 'package:study_pomodoro/state/inbox_controller.dart';
import 'package:study_pomodoro/state/settings_controller.dart';
import 'package:study_pomodoro/state/study_controller.dart';
import 'package:study_pomodoro/state/timer_controller.dart';
import 'package:study_pomodoro/ui/navigation.dart';
import 'package:study_pomodoro/ui/screens/settings_screen.dart';

import '../support/fakes.dart';

/// Settings is a lazy list: scroll until [finder] is built and on screen.
Future<void> scrollSettingsTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    300,
    scrollable: find
        .descendant(
            of: find.byType(SettingsScreen), matching: find.byType(Scrollable))
        .first,
  );
  await tester.pumpAndSettle();
}

void main() {
  late FakeAlerts alerts;
  late FakeControl control;

  setUp(() {
    alerts = FakeAlerts();
    control = FakeControl();
  });

  Future<TimerController> pumpApp(
    WidgetTester tester, {
    List<FocusSession> sessions = const [],
    DateTime Function()? clock,
  }) async {
    // A typical phone screen (360 × 800 dp).
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final repo = memoryRepository();
    final settings = SettingsController(repo, const TimerSettings());
    final history = HistoryController(repo, sessions);
    final study = StudyController(repo, const [], const []);
    final timer = TimerController(
      repo: repo,
      settings: settings,
      history: history,
      study: study,
      alerts: alerts,
      control: control,
      noise: FakeNoise(),
      screenAwake: FakeAwake(),
      initialState: TimerState.initial(settings.value),
      clock: clock,
    );
    final inbox = InboxController(control);
    await tester.pumpWidget(StudyPomodoroApp(
      settings: settings,
      history: history,
      study: study,
      timer: timer,
      inbox: inbox,
      alerts: alerts,
    ));
    await timer.init();
    await inbox.init();
    await tester.pumpAndSettle();
    return timer;
  }

  testWidgets('start, tick and pause on the timer screen', (tester) async {
    var now = DateTime(2026, 12, 1, 9);
    final timer = await pumpApp(tester, clock: () => now);
    expect(find.text('25:00'), findsOneWidget);
    expect(find.text('Ready to focus'), findsOneWidget);

    await tester.tap(find.text('Start'));
    await tester.pump();
    expect(find.text('Pause'), findsOneWidget);
    expect(alerts.syncedStates.last.isRunning, isTrue);

    now = now.add(const Duration(minutes: 1, seconds: 1));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('23:59'), findsOneWidget);

    await tester.tap(find.text('Pause'));
    await tester.pump();
    expect(find.text('Resume'), findsOneWidget);
    expect(timer.state.isPaused, isTrue);
  });

  testWidgets('the inbox lists notifications and dismisses them', (tester) async {
    control.active = [
      notification('a1', title: 'Sam'),
      notification('a2', pkg: 'com.mail', app: 'Mail', title: 'Invoice'),
    ];
    control.held = [notification('h1', title: 'Held message')];
    await pumpApp(tester);

    await tester.tap(find.text('Inbox'));
    await tester.pumpAndSettle();
    expect(find.text('Sam'), findsOneWidget);
    expect(find.text('Invoice'), findsOneWidget);

    await tester.drag(find.text('Sam'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(control.dismissed, ['a1']);
    expect(find.text('Sam'), findsNothing);

    await tester.tap(find.descendant(
      of: find.byType(SegmentedButton<InboxView>),
      matching: find.textContaining('Held'),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Held message'), findsOneWidget);

    await tester.tap(find.text('Held message'));
    await tester.pumpAndSettle();
    expect(control.opened, ['h1']);
  });

  testWidgets('the inbox explains how to allow notification access',
      (tester) async {
    control.accessGranted = false;
    await pumpApp(tester);
    await tester.tap(find.text('Inbox'));
    await tester.pumpAndSettle();
    expect(find.text('Allow notification access'), findsOneWidget);
    expect(find.text('Open settings'), findsOneWidget);
  });

  testWidgets('blocking an app on the Blocked apps screen', (tester) async {
    control.apps = const [
      AppInfo(packageName: 'com.chat', name: 'Chat'),
      AppInfo(packageName: 'com.mail', name: 'Mail'),
    ];
    await pumpApp(tester);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await scrollSettingsTo(tester, find.text('Blocked apps'));
    await tester.tap(find.text('Blocked apps'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(SwitchListTile, 'Chat'));
    await tester.pumpAndSettle();
    expect(control.blocked, {'com.chat'});
  });

  testWidgets('stats show the weekly chart and its table view', (tester) async {
    final today = DateTime.now();
    final sessions = [
      for (var i = 0; i < 3; i++)
        FocusSession(
          id: '$i',
          startedAt: DateTime(today.year, today.month, today.day, 8 + i),
          endedAt: DateTime(today.year, today.month, today.day, 8 + i, 25),
          planned: const Duration(minutes: 25),
          focused: const Duration(minutes: 25),
          completed: true,
        ),
    ];
    await pumpApp(tester, sessions: sessions);
    await tester.tap(find.text('Stats'));
    await tester.pumpAndSettle();

    expect(find.text('Pomodoros, last 7 days'), findsOneWidget);
    expect(find.byType(BarChart), findsOneWidget);
    expect(find.text('1 h 15 min'), findsOneWidget); // focus today

    await tester.ensureVisible(find.text('Show as table'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show as table'));
    await tester.pumpAndSettle();
    expect(find.byType(BarChart), findsNothing);
    expect(find.text('Pomodoros'), findsOneWidget);
  });

  testWidgets('automatic blocking can be switched off', (tester) async {
    final timer = await pumpApp(tester);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    final label = find.text('Block automatically during focus');
    await scrollSettingsTo(tester, label);
    await tester.tap(label);
    await tester.pumpAndSettle();
    expect(timer.settings.blockDuringFocus, isFalse);
  });
}
