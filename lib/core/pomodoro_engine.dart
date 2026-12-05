import '../models/phase.dart';
import '../models/phone.dart';
import '../models/timer_settings.dart';
import '../models/timer_state.dart';

/// A focus phase that ended — completed, or stopped early by skip/reset.
class FocusResult {
  const FocusResult({
    required this.startedAt,
    required this.endedAt,
    required this.planned,
    required this.focused,
    required this.completed,
    this.subjectId,
    this.taskId,
  });

  final DateTime startedAt;
  final DateTime endedAt;
  final Duration planned;
  final Duration focused;
  final bool completed;
  final String? subjectId;
  final String? taskId;
}

/// The new timer state plus any focus phases that ended along the way.
class EngineResult {
  const EngineResult(this.state, [this.finished = const []]);

  final TimerState state;
  final List<FocusResult> finished;
}

/// A future moment when the running phase will end.
class PlannedBoundary {
  const PlannedBoundary({
    required this.at,
    required this.ending,
    required this.next,
    required this.nextAutoStarts,
    this.nextEndsAt,
  });

  final DateTime at;
  final Phase ending;
  final Phase next;
  final bool nextAutoStarts;
  final DateTime? nextEndsAt;
}

/// All timer rules, as pure functions of (state, settings, now).
///
/// Every operation first [reconcile]s, so it always acts on an up-to-date
/// state even if a phase ended a moment ago.
class PomodoroEngine {
  const PomodoroEngine();

  /// Starts an idle phase or resumes a paused one.
  EngineResult start(TimerState s, TimerSettings settings, DateTime now) {
    final r = reconcile(s, settings, now);
    final st = r.state;
    if (st.isRunning) return r;
    return EngineResult(
      st.copyWith(
        status: TimerStatus.running,
        endAt: now.add(st.remaining),
        phaseStartedAt: st.phaseStartedAt ?? now,
      ),
      r.finished,
    );
  }

  EngineResult pause(TimerState s, TimerSettings settings, DateTime now) {
    final r = reconcile(s, settings, now);
    final st = r.state;
    if (!st.isRunning) return r;
    return EngineResult(
      st.copyWith(
        status: TimerStatus.paused,
        remaining: st.remainingAt(now),
        endAt: null,
      ),
      r.finished,
    );
  }

  /// Ends the current phase now and moves to the next one. A focus phase
  /// stopped early is reported as incomplete and doesn't count toward the
  /// long-break cycle.
  EngineResult skip(TimerState s, TimerSettings settings, DateTime now) {
    final r = reconcile(s, settings, now);
    final finished = [...r.finished];
    final partial = _partialFocus(r.state, settings, now);
    if (partial != null) finished.add(partial);
    return EngineResult(
      _advance(r.state, settings, at: now, completed: false),
      finished,
    );
  }

  /// Puts the current phase back to its full length, stopped.
  EngineResult reset(TimerState s, TimerSettings settings, DateTime now) {
    final r = reconcile(s, settings, now);
    return _stoppedAt(r, r.state.phase, settings, now);
  }

  /// Jumps to [phase], stopped (e.g. to take a long break early).
  EngineResult switchTo(
      Phase phase, TimerState s, TimerSettings settings, DateTime now) {
    final r = reconcile(s, settings, now);
    return _stoppedAt(r, phase, settings, now);
  }

  /// Starts a fresh set: focus, stopped, with the cycle count back at zero.
  EngineResult resetCycle(TimerState s, TimerSettings settings, DateTime now) {
    final r = _stoppedAt(reconcile(s, settings, now), Phase.focus, settings, now);
    return EngineResult(r.state.copyWith(cycleCount: 0), r.finished);
  }

  /// Catches up with the clock: completes every phase whose end time has
  /// passed (e.g. while the app was closed), applying auto-start rules.
  EngineResult reconcile(TimerState s, TimerSettings settings, DateTime now) {
    var st = s;
    final finished = <FocusResult>[];
    var guard = 0;
    while (st.isRunning &&
        st.endAt != null &&
        !now.isBefore(st.endAt!) &&
        guard++ < 64) {
      final endedAt = st.endAt!;
      if (st.phase == Phase.focus) {
        finished.add(FocusResult(
          startedAt: st.phaseStartedAt ?? endedAt.subtract(st.phaseDuration),
          endedAt: endedAt,
          planned: st.phaseDuration,
          focused: st.phaseDuration,
          completed: true,
          subjectId: st.subjectId,
          taskId: st.taskId,
        ));
      }
      st = _advance(st, settings, at: endedAt, completed: true);
    }
    return EngineResult(st, finished);
  }

  /// New durations apply right away to a phase that hasn't started; a
  /// started phase keeps its length and the change applies from the next one.
  TimerState applySettings(TimerState s, TimerSettings settings) {
    if (!s.isIdle) return s;
    final d = settings.durationOf(s.phase);
    if (d == s.phaseDuration && d == s.remaining) return s;
    return s.copyWith(phaseDuration: d, remaining: d);
  }

  /// Upcoming phase ends, following auto-start as far as it goes. It always
  /// stops after a long break, so the list stays short.
  List<PlannedBoundary> plan(TimerState s, TimerSettings settings,
      {int maxPhases = 12}) {
    final out = <PlannedBoundary>[];
    var st = s;
    while (st.isRunning && st.endAt != null && out.length < maxPhases) {
      final at = st.endAt!;
      final next = _advance(st, settings, at: at, completed: true);
      out.add(PlannedBoundary(
        at: at,
        ending: st.phase,
        next: next.phase,
        nextAutoStarts: next.isRunning,
        nextEndsAt: next.isRunning ? next.endAt : null,
      ));
      st = next;
    }
    return out;
  }

  /// When focus will be running: the current focus phase (from its latest
  /// start or resume) plus any focus phases that will auto-start after it.
  List<TimeWindow> focusWindows(TimerState s, TimerSettings settings,
      {int maxPhases = 12}) {
    final out = <TimeWindow>[];
    var st = s;
    var steps = 0;
    while (st.isRunning && st.endAt != null && steps++ < maxPhases) {
      final end = st.endAt!;
      if (st.phase == Phase.focus) {
        out.add(TimeWindow(end.subtract(st.remaining), end));
      }
      st = _advance(st, settings, at: end, completed: true);
    }
    return out;
  }

  // -------------------------------------------------------------------------

  EngineResult _stoppedAt(
      EngineResult r, Phase phase, TimerSettings settings, DateTime now) {
    final finished = [...r.finished];
    final partial = _partialFocus(r.state, settings, now);
    if (partial != null) finished.add(partial);
    final d = settings.durationOf(phase);
    return EngineResult(
      r.state.copyWith(
        phase: phase,
        status: TimerStatus.idle,
        phaseDuration: d,
        remaining: d,
        endAt: null,
        phaseStartedAt: null,
      ),
      finished,
    );
  }

  /// The phase after [s]'s phase, which ended at [at].
  TimerState _advance(TimerState s, TimerSettings settings,
      {required DateTime at, required bool completed}) {
    var cycle = s.cycleCount;
    final Phase next;
    switch (s.phase) {
      case Phase.focus:
        if (completed) cycle += 1;
        next = cycle >= settings.longBreakEvery
            ? Phase.longBreak
            : Phase.shortBreak;
      case Phase.shortBreak:
        next = Phase.focus;
      case Phase.longBreak:
        cycle = 0;
        next = Phase.focus;
    }
    final duration = settings.durationOf(next);
    final autoStart = _autoStarts(s.phase, next, settings);
    return s.copyWith(
      phase: next,
      status: autoStart ? TimerStatus.running : TimerStatus.idle,
      phaseDuration: duration,
      remaining: duration,
      endAt: autoStart ? at.add(duration) : null,
      phaseStartedAt: autoStart ? at : null,
      cycleCount: cycle,
    );
  }

  bool _autoStarts(Phase ended, Phase next, TimerSettings settings) {
    if (next.isBreak) return settings.autoStartBreaks;
    // After a long break, focus always waits for you: a finished set is a
    // natural place to stop.
    if (ended == Phase.longBreak) return false;
    return settings.autoStartFocus;
  }

  /// A started focus phase that is being cut short, if it lasted at least a
  /// minute (one second in test mode).
  FocusResult? _partialFocus(
      TimerState st, TimerSettings settings, DateTime now) {
    if (st.phase != Phase.focus || st.isIdle) return null;
    final focused = st.elapsedAt(now);
    if (focused < settings.unit) return null;
    return FocusResult(
      startedAt: st.phaseStartedAt ?? now.subtract(focused),
      endedAt: now,
      planned: st.phaseDuration,
      focused: focused,
      completed: false,
      subjectId: st.subjectId,
      taskId: st.taskId,
    );
  }
}
