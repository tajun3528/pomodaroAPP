import 'package:flutter/foundation.dart';

enum AppTab { timer, tasks, inbox, stats, settings }

enum InboxView { phone, held }

/// Which tab (and inbox list) is showing; lets any screen jump to another.
class AppNavigation extends ChangeNotifier {
  AppTab _tab = AppTab.timer;
  InboxView _inboxView = InboxView.phone;

  AppTab get tab => _tab;
  InboxView get inboxView => _inboxView;

  void goTo(AppTab tab) {
    if (_tab == tab) return;
    _tab = tab;
    notifyListeners();
  }

  void showInbox(InboxView view) {
    _tab = AppTab.inbox;
    _inboxView = view;
    notifyListeners();
  }

  void setInboxView(InboxView view) {
    if (_inboxView == view) return;
    _inboxView = view;
    notifyListeners();
  }
}
