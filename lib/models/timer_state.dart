import 'phase.dart';
import 'timer_settings.dart';

enum TimerStatus { idle, running, paused }

/// A snapshot of the timer. It never stores a ticking counter: while running
/// it stores [endAt], and the time left is always `endAt - now`. That keeps it
/// correct when the screen is locked or the app is killed.
class TimerState {
  const TimerState({
    required this.phase,
    required this.status,
    required this.phaseDuration,
    required this.remaining,
    this.endAt,
    this.phaseStartedAt,
    this.cycleCount = 0,
    this.subjectId,
    this.taskId,
  });

  factory TimerState.initial(TimerSettings settings) {
    final d = settings.durationOf(Phase.focus);
    return TimerState(
      phase: Phase.focus,
      status: TimerStatus.idle,
      phaseDuration: d,
      remaining: d,
    );
  }

  final Phase phase;
  final TimerStatus status;

  /// Planned length of the current phase.
  final Duration phaseDuration;

  /// Time left when idle or paused. While running it holds the time left at
  /// the moment the phase was (re)started, so `endAt - remaining` is that moment.
  final Duration remaining;

  /// When the running phase ends. Only set while running.
  final DateTime? endAt;

  /// When the current phase was first started (null until started).
  final DateTime? phaseStartedAt;

  /// Focus sessions completed since the last long break.
  final int cycleCount;

  /// What you are studying; recorded with each focus session.
  final String? subjectId;
  final String? taskId;

  bool get isRunning => status == TimerStatus.running;
  bool get isPaused => status == TimerStatus.paused;
  bool get isIdle => status == TimerStatus.idle;

  Duration remainingAt(DateTime now) {
    if (isRunning && endAt != null) {
      final left = endAt!.difference(now);
      return left.isNegative ? Duration.zero : left;
    }
    return remaining;
  }

  Duration elapsedAt(DateTime now) => phaseDuration - remainingAt(now);

  /// 0.0 at the start of the phase, 1.0 at the end.
  double progressAt(DateTime now) {
    final total = phaseDuration.inMilliseconds;
    if (total <= 0) return 0;
    return (elapsedAt(now).inMilliseconds / total).clamp(0.0, 1.0);
  }

  static const Object _unset = Object();

  TimerState copyWith({
    Phase? phase,
    TimerStatus? status,
    Duration? phaseDuration,
    Duration? remaining,
    Object? endAt = _unset,
    Object? phaseStartedAt = _unset,
    int? cycleCount,
    Object? subjectId = _unset,
    Object? taskId = _unset,
  }) {
    return TimerState(
      phase: phase ?? this.phase,
      status: status ?? this.status,
      phaseDuration: phaseDuration ?? this.phaseDuration,
      remaining: remaining ?? this.remaining,
      endAt: identical(endAt, _unset) ? this.endAt : endAt as DateTime?,
      phaseStartedAt: identical(phaseStartedAt, _unset)
          ? this.phaseStartedAt
          : phaseStartedAt as DateTime?,
      cycleCount: cycleCount ?? this.cycleCount,
      subjectId:
          identical(subjectId, _unset) ? this.subjectId : subjectId as String?,
      taskId: identical(taskId, _unset) ? this.taskId : taskId as String?,
    );
  }

  Map<String, Object?> toJson() => {
        'phase': phase.name,
        'status': status.name,
        'phaseDurationMs': phaseDuration.inMilliseconds,
        'remainingMs': remaining.inMilliseconds,
        'endAt': endAt?.millisecondsSinceEpoch,
        'phaseStartedAt': phaseStartedAt?.millisecondsSinceEpoch,
        'cycleCount': cycleCount,
        'subjectId': subjectId,
        'taskId': taskId,
      };

  /// Returns null if the stored data is unusable.
  static TimerState? fromJson(Map<String, Object?> json) {
    final phase = Phase.values.asNameMap()[json['phase']];
    final status = TimerStatus.values.asNameMap()[json['status']];
    final durationMs = (json['phaseDurationMs'] as num?)?.toInt();
    final remainingMs = (json['remainingMs'] as num?)?.toInt();
    if (phase == null ||
        status == null ||
        durationMs == null ||
        remainingMs == null) {
      return null;
    }
    DateTime? time(String key) {
      final ms = (json[key] as num?)?.toInt();
      return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
    }

    final endAt = time('endAt');
    if (status == TimerStatus.running && endAt == null) return null;
    return TimerState(
      phase: phase,
      status: status,
      phaseDuration: Duration(milliseconds: durationMs),
      remaining: Duration(milliseconds: remainingMs),
      endAt: status == TimerStatus.running ? endAt : null,
      phaseStartedAt: time('phaseStartedAt'),
      cycleCount: (json['cycleCount'] as num?)?.toInt() ?? 0,
      subjectId: json['subjectId'] as String?,
      taskId: json['taskId'] as String?,
    );
  }
}
