import 'dart:ui' show Color, PlatformDispatcher;

import 'package:intl/intl.dart';

import '../models/phase.dart';

/// Brand colors for each phase (used in the UI and on notifications).
Color phaseColor(Phase phase) => switch (phase) {
      Phase.focus => const Color(0xFFE8533F),
      Phase.shortBreak => const Color(0xFF2E9E6A),
      Phase.longBreak => const Color(0xFF3D7FD9),
    };

/// "14:05" or "2:05 PM", following the phone's 24-hour setting.
String formatClock(DateTime t) {
  final use24h = PlatformDispatcher.instance.alwaysUse24HourFormat;
  return (use24h ? DateFormat.Hm() : DateFormat.jm()).format(t);
}

/// "24:59", or "1:04:59" for an hour or more. Rounds up so the display
/// reaches 00:00 exactly when time is up.
String formatCountdown(Duration d) {
  final total = (d.inMilliseconds / 1000).ceil().clamp(0, 1 << 31);
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

/// "25 min", "1 h 05 min", "0 min".
String formatMinutes(Duration d) {
  final minutes = d.inMinutes;
  if (minutes < 60) return '$minutes min';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '$h h' : '$h h ${m.toString().padLeft(2, '0')} min';
}

/// "Just now", "5 min ago", "14:05", "Mon 14:05", "3 Dec".
String formatWhen(DateTime t, DateTime now) {
  final diff = now.difference(t);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  final sameDay = t.year == now.year && t.month == now.month && t.day == now.day;
  if (sameDay) return formatClock(t);
  if (diff.inDays < 6) return '${DateFormat.E().format(t)} ${formatClock(t)}';
  return DateFormat.MMMd().format(t);
}
