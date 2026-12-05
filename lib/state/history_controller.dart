import 'package:flutter/foundation.dart';

import '../core/stats_calculator.dart';
import '../data/app_repository.dart';
import '../models/study.dart';

/// The focus-session history and the stats derived from it.
class HistoryController extends ChangeNotifier {
  HistoryController(this._repo, List<FocusSession> sessions)
      : _sessions = [...sessions]
          ..sort((a, b) => a.startedAt.compareTo(b.startedAt));

  final AppRepository _repo;
  List<FocusSession> _sessions;
  StatsCalculator? _stats;

  /// Oldest first.
  List<FocusSession> get sessions => List.unmodifiable(_sessions);

  StatsCalculator get stats => _stats ??= StatsCalculator(_sessions);

  Future<void> addAll(List<FocusSession> added) async {
    if (added.isEmpty) return;
    _sessions = [..._sessions, ...added]
      ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
    await _save();
  }

  Future<void> delete(String id) async {
    _sessions = _sessions.where((s) => s.id != id).toList();
    await _save();
  }

  Future<void> clear() async {
    _sessions = [];
    await _save();
  }

  Future<void> _save() async {
    _stats = null;
    notifyListeners();
    await _repo.saveSessions(_sessions);
  }
}
