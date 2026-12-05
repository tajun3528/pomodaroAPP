import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'common.dart';

/// The big circular countdown.
class TimerRing extends StatelessWidget {
  const TimerRing({
    super.key,
    required this.size,
    required this.progress,
    required this.color,
    required this.trackColor,
    required this.label,
    required this.time,
    required this.caption,
  });

  final double size;

  /// 0.0 – 1.0 of the phase done.
  final double progress;
  final Color color;
  final Color trackColor;
  final String label;
  final String time;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: '$label, $time left. $caption',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _RingPainter(
              progress: progress, color: color, track: trackColor),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  time,
                  style: TextStyle(
                    fontSize: size * 0.21,
                    fontWeight: FontWeight.w600,
                    height: 1.15,
                    // Digits change every second; equal widths stop jitter.
                    fontFeatures: tabularFigures,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                Text(
                  caption,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(
      {required this.progress, required this.color, required this.track});

  final double progress;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.045;
    final center = size.center(Offset.zero);
    final radius = (size.width - stroke) / 2;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    if (progress <= 0) return;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress.clamp(0.0, 1.0),
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color || old.track != track;
}

/// Dots for the focus sessions in the current set (before a long break).
class CycleDots extends StatelessWidget {
  const CycleDots({
    super.key,
    required this.total,
    required this.done,
    required this.inProgress,
    required this.color,
  });

  final int total;
  final int done;

  /// A focus session of this set is running or paused.
  final bool inProgress;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = done.clamp(0, total);
    final caption = shown >= total
        ? 'Set complete: time for a long break'
        : '$shown of $total done before a long break';
    return Semantics(
      label: caption,
      excludeSemantics: true,
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < total; i++)
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i < shown
                        ? color
                        : i == shown && inProgress
                            ? color.withValues(alpha: 0.35)
                            : theme.colorScheme.outlineVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            caption,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
