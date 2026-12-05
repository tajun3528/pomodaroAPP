import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'services/timer_alerts.dart';
import 'state/history_controller.dart';
import 'state/inbox_controller.dart';
import 'state/settings_controller.dart';
import 'state/study_controller.dart';
import 'state/timer_controller.dart';
import 'ui/navigation.dart';
import 'ui/screens/blocked_apps_screen.dart';
import 'ui/screens/inbox_screen.dart';
import 'ui/screens/settings_screen.dart';
import 'ui/screens/stats_screen.dart';
import 'ui/screens/tasks_screen.dart';
import 'ui/screens/timer_screen.dart';
import 'ui/theme.dart';

class StudyPomodoroApp extends StatelessWidget {
  const StudyPomodoroApp({
    super.key,
    required this.settings,
    required this.history,
    required this.study,
    required this.timer,
    required this.inbox,
    required this.alerts,
  });

  final SettingsController settings;
  final HistoryController history;
  final StudyController study;
  final TimerController timer;
  final InboxController inbox;
  final TimerAlerts alerts;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: history),
        ChangeNotifierProvider.value(value: study),
        ChangeNotifierProvider.value(value: timer),
        ChangeNotifierProvider.value(value: inbox),
        Provider<TimerAlerts>.value(value: alerts),
        ChangeNotifierProvider(create: (_) => AppNavigation()),
      ],
      child: MaterialApp(
        title: 'Study Pomodoro',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        home: const HomeShell(),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final InboxController _inbox;

  @override
  void initState() {
    super.initState();
    _inbox = context.read<InboxController>()..addListener(_onInboxChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onInboxChanged());
  }

  @override
  void dispose() {
    _inbox.removeListener(_onInboxChanged);
    super.dispose();
  }

  /// Opens screens that notifications asked for, and shows the
  /// "held while you studied" banner when blocking ends with the app open.
  void _onInboxChanged() {
    if (!mounted) return;
    final nav = context.read<AppNavigation>();
    switch (_inbox.takePendingRoute()) {
      case 'held':
        Navigator.of(context).popUntil((r) => r.isFirst);
        nav.showInbox(InboxView.held);
      case 'blocked':
        nav.goTo(AppTab.inbox);
        Navigator.of(context).push(BlockedAppsScreen.route());
    }
    final count = _inbox.takeSummary();
    if (count != null && count > 0) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(count == 1
            ? '1 notification was held while you studied'
            : '$count notifications were held while you studied'),
        action: SnackBarAction(
          label: 'View',
          onPressed: () => nav.showInbox(InboxView.held),
        ),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<AppNavigation>();
    final held = context.select<InboxController, int>((c) => c.held.length);
    Widget inboxIcon(IconData icon) => Badge(
          isLabelVisible: held > 0,
          label: Text(held > 99 ? '99+' : '$held'),
          child: Icon(icon),
        );

    return Scaffold(
      body: IndexedStack(
        index: nav.tab.index,
        children: const [
          TimerScreen(),
          TasksScreen(),
          InboxScreen(),
          StatsScreen(),
          SettingsScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: nav.tab.index,
        onDestinationSelected: (i) => nav.goTo(AppTab.values[i]),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.timer_outlined),
            selectedIcon: Icon(Icons.timer),
            label: 'Timer',
          ),
          const NavigationDestination(
            icon: Icon(Icons.checklist_outlined),
            selectedIcon: Icon(Icons.checklist),
            label: 'Tasks',
          ),
          NavigationDestination(
            icon: inboxIcon(Icons.notifications_none),
            selectedIcon: inboxIcon(Icons.notifications),
            label: 'Inbox',
          ),
          const NavigationDestination(
            icon: Icon(Icons.insights_outlined),
            selectedIcon: Icon(Icons.insights),
            label: 'Stats',
          ),
          const NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
