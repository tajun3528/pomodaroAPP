import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/csv_exporter.dart';
import '../state/history_controller.dart';
import '../state/study_controller.dart';

/// Writes the session history to a CSV file and opens the share sheet.
Future<void> exportHistoryCsv(BuildContext context) async {
  final history = context.read<HistoryController>();
  final study = context.read<StudyController>();
  final messenger = ScaffoldMessenger.of(context);
  if (history.sessions.isEmpty) {
    messenger.showSnackBar(
        const SnackBar(content: Text('No study sessions to export yet.')));
    return;
  }
  final csv = sessionsToCsv(
    history.sessions,
    subjectName: (id) => study.subjectById(id)?.name ?? '',
    taskTitle: (id) => study.taskById(id)?.title ?? '',
  );
  try {
    final dir = await getTemporaryDirectory();
    final stamp = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final file = File('${dir.path}${Platform.pathSeparator}study-history-$stamp.csv');
    await file.writeAsString(csv);
    await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path, mimeType: 'text/csv')],
      subject: 'Study history',
    ));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Couldn\'t export: $e')));
  }
}
