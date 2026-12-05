import 'package:flutter/foundation.dart';

import '../data/app_repository.dart';
import '../models/timer_settings.dart';

class SettingsController extends ChangeNotifier {
  SettingsController(this._repo, this._value);

  final AppRepository _repo;
  TimerSettings _value;

  TimerSettings get value => _value;

  Future<void> update(TimerSettings Function(TimerSettings s) change) async {
    final next = change(_value);
    if (next == _value) return;
    _value = next;
    notifyListeners();
    await _repo.saveSettings(next);
  }
}
