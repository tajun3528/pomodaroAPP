import 'dart:math' as math;

import '../models/study.dart';

/// Totals for one calendar day (phone's local time).
class DayTotal {
  const DayTotal(this.day, this.pomodoros, this.focus);

  final DateTime day;

  /// Completed focus sessions.
  final int pomodoros;

  /// All focused time, including sessions stopped early.
  final Duration focus;
}

class Streak {
  const Streak(this.current, this.best);

  final int current;
  final int best;
}

/// Pure statistics over the session history.
class StatsCalculator {
  StatsCalculator(List<FocusSession> sessions) {
    for (final s in sessions) {
      final day = dayOf(s.startedAt);
      final t = _byDay[day];
      _byDay[day] = DayTotal(
        day,
        (t?.pomodoros ?? 0) + (s.completed ? 1 : 0),
        (t?.focus ?? Duration.zero) + s.focused,
      );
    }
    _sessions = sessions;
  }

  final Map<DateTime, DayTotal> _byDay = {};
  late final List<FocusSession> _sessions;

  /// Midnight (local time) of the day [t] falls on.
  static DateTime dayOf(DateTime t) {
    final l = t.toLocal();
    return DateTime(l.year, l.month, l.day);
  }

  static DateTime _addDays(DateTime day, int days) =>
      DateTime(day.year, day.month, day.day + days);

  DayTotal dayTotal(DateTime anyTimeThatDay) {
    final day = dayOf(anyTimeThatDay);
    return _byDay[day] ?? DayTotal(day, 0, Duration.zero);
  }

  /// The last [n] days ending today, oldest first, including empty days.
  List<DayTotal> lastDays(DateTime now, int n) {
    final today = dayOf(now);
    return [
      for (var i = n - 1; i >= 0; i--) dayTotal(_addDays(today, -i)),
    ];
  }

  /// Days in a row on which the goal was met. The current streak counts back
  /// from today, or from yesterday if today's goal isn't met yet.
  Streak streak(DateTime now, int goal) {
    final g = math.max(1, goal);
    bool met(DateTime day) => dayTotal(day).pomodoros >= g;

    final today = dayOf(now);
    var day = met(today) ? today : _addDays(today, -1);
    var current = 0;
    while (met(day)) {
      current++;
      day = _addDays(day, -1);
    }

    final metDays = _byDay.values
        .where((t) => t.pomodoros >= g)
        .map((t) => t.day)
        .toList()
      ..sort();
    var best = 0;
    var run = 0;
    DateTime? previous;
    for (final d in metDays) {
      run = previous != null && _addDays(previous, 1) == d ? run + 1 : 1;
      best = math.max(best, run);
      previous = d;
    }
    return Streak(current, math.max(best, current));
  }

  /// Focused time per subject id (null = no subject) for sessions that
  /// started within [from, to).
  Map<String?, Duration> focusBySubject(DateTime from, DateTime to) {
    final out = <String?, Duration>{};
    for (final s in _sessions) {
      if (s.startedAt.isBefore(from) || !s.startedAt.isBefore(to)) continue;
      out[s.subjectId] = (out[s.subjectId] ?? Duration.zero) + s.focused;
    }
    return out;
  }
}
