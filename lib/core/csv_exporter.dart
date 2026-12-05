import 'package:intl/intl.dart';

import '../models/study.dart';

/// Turns the session history into a CSV file that opens cleanly in Excel,
/// Google Sheets and Numbers (UTF-8 with BOM, CRLF line endings).
String sessionsToCsv(
  List<FocusSession> sessions, {
  required String Function(String? subjectId) subjectName,
  required String Function(String? taskId) taskTitle,
}) {
  final date = DateFormat('yyyy-MM-dd');
  final time = DateFormat('HH:mm');
  String minutes(Duration d) => (d.inSeconds / 60).toStringAsFixed(1);

  final rows = <List<String>>[
    [
      'Date',
      'Start',
      'End',
      'Subject',
      'Task',
      'Planned (min)',
      'Focused (min)',
      'Completed',
    ],
  ];
  final sorted = [...sessions]
    ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
  for (final s in sorted) {
    rows.add([
      date.format(s.startedAt),
      time.format(s.startedAt),
      time.format(s.endedAt),
      csvText(subjectName(s.subjectId)),
      csvText(taskTitle(s.taskId)),
      minutes(s.planned),
      minutes(s.focused),
      s.completed ? 'yes' : 'no',
    ]);
  }
  return '﻿${rows.map((r) => r.join(',')).join('\r\n')}\r\n';
}

/// Escapes a free-text cell. Text starting with = + - @ is prefixed with an
/// apostrophe so spreadsheet apps don't run it as a formula.
String csvText(String value) {
  var v = value;
  if (v.isNotEmpty && '=+-@\t\r'.contains(v[0])) v = "'$v";
  if (v.contains(RegExp(r'[",\r\n]'))) v = '"${v.replaceAll('"', '""')}"';
  return v;
}
