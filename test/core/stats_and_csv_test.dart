import 'package:flutter_test/flutter_test.dart';
import 'package:study_pomodoro/core/csv_exporter.dart';
import 'package:study_pomodoro/core/stats_calculator.dart';
import 'package:study_pomodoro/models/study.dart';

void main() {
  final now = DateTime(2026, 12, 10, 18);
  var nextId = 0;

  FocusSession session(DateTime start,
      {int minutes = 25, bool completed = true, String? subject}) {
    return FocusSession(
      id: '${nextId++}',
      startedAt: start,
      endedAt: start.add(Duration(minutes: minutes)),
      planned: const Duration(minutes: 25),
      focused: Duration(minutes: minutes),
      completed: completed,
      subjectId: subject,
    );
  }

  /// [count] completed sessions on the day [daysAgo] before [now].
  List<FocusSession> day(int daysAgo, int count, {String? subject}) => [
        for (var i = 0; i < count; i++)
          session(DateTime(now.year, now.month, now.day - daysAgo, 8 + i),
              subject: subject),
      ];

  group('StatsCalculator', () {
    test('totals per day count completed sessions and all focused time', () {
      final stats = StatsCalculator([
        ...day(0, 2),
        session(DateTime(2026, 12, 10, 14), minutes: 10, completed: false),
      ]);
      final today = stats.dayTotal(now);
      expect(today.pomodoros, 2);
      expect(today.focus, const Duration(minutes: 60));
    });

    test('the last 7 days come oldest first and include empty days', () {
      final stats = StatsCalculator([...day(0, 1), ...day(6, 3)]);
      final week = stats.lastDays(now, 7);
      expect(week, hasLength(7));
      expect(week.first.day, DateTime(2026, 12, 4));
      expect(week.first.pomodoros, 3);
      expect(week.last.day, DateTime(2026, 12, 10));
      expect(week.last.pomodoros, 1);
      expect(week[3].pomodoros, 0);
    });

    test('the streak counts from yesterday until today\'s goal is met', () {
      final stats = StatsCalculator([...day(1, 2), ...day(2, 2), ...day(3, 2)]);
      expect(stats.streak(now, 2).current, 3);
    });

    test('meeting today\'s goal extends the streak', () {
      final stats = StatsCalculator(
          [...day(0, 2), ...day(1, 2), ...day(2, 2), ...day(3, 2)]);
      expect(stats.streak(now, 2).current, 4);
    });

    test('a missed day breaks the streak; the best run is remembered', () {
      final stats = StatsCalculator([
        ...day(1, 2),
        ...day(3, 2), ...day(4, 2), ...day(5, 2), // gap on day 2
      ]);
      final streak = stats.streak(now, 2);
      expect(streak.current, 1);
      expect(streak.best, 3);
    });

    test('days below the goal do not count', () {
      final stats = StatsCalculator([...day(0, 1), ...day(1, 1)]);
      expect(stats.streak(now, 2).current, 0);
      expect(stats.streak(now, 1).current, 2);
    });

    test('focus by subject only counts sessions in the range', () {
      final stats = StatsCalculator([
        ...day(0, 2, subject: 'math'),
        ...day(1, 1, subject: 'bio'),
        ...day(9, 4, subject: 'math'),
        ...day(0, 1),
      ]);
      final bySubject =
          stats.focusBySubject(DateTime(2026, 12, 4), DateTime(2026, 12, 11));
      expect(bySubject['math'], const Duration(minutes: 50));
      expect(bySubject['bio'], const Duration(minutes: 25));
      expect(bySubject[null], const Duration(minutes: 25));
    });
  });

  group('CSV export', () {
    test('has a BOM, a header, CRLF lines and one row per session', () {
      final csv = sessionsToCsv(
        [session(DateTime(2026, 12, 1, 9, 5), subject: 'm')],
        subjectName: (id) => id == 'm' ? 'Math' : '',
        taskTitle: (_) => '',
      );
      expect(csv.startsWith('﻿'), isTrue);
      final lines = csv.substring(1).split('\r\n');
      expect(lines[0],
          'Date,Start,End,Subject,Task,Planned (min),Focused (min),Completed');
      expect(lines[1], '2026-12-01,09:05,09:30,Math,,25.0,25.0,yes');
      expect(lines[2], '', reason: 'file ends with a line break');
    });

    test('rows are sorted oldest first', () {
      final csv = sessionsToCsv(
        [session(DateTime(2026, 12, 2, 9)), session(DateTime(2026, 12, 1, 9))],
        subjectName: (_) => '',
        taskTitle: (_) => '',
      );
      final lines = csv.substring(1).split('\r\n');
      expect(lines[1], startsWith('2026-12-01'));
      expect(lines[2], startsWith('2026-12-02'));
    });

    test('quotes commas, quotes and line breaks', () {
      expect(csvText('Read, then write'), '"Read, then write"');
      expect(csvText('The "big" test'), '"The ""big"" test"');
      expect(csvText('two\nlines'), '"two\nlines"');
      expect(csvText('plain'), 'plain');
    });

    test('defuses spreadsheet formulas', () {
      expect(csvText('=SUM(A1)'), "'=SUM(A1)");
      expect(csvText('+1'), "'+1");
      expect(csvText('-x'), "'-x");
      expect(csvText('@cmd'), "'@cmd");
    });
  });
}
