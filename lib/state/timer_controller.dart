import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:uuid/uuid.dart';

import '../core/pomodoro_engine.dart';
import '../data/app_repository.dart';
import '../models/phase.dart';
import '../models/study.dart';
import '../models/timer_settings.dart';
import '../models/timer_state.dart';
import '../services/focus_aids.dart';
import '../services/notification_control.dart';
import '../services/timer_alerts.dart';
import 'history_controller.dart';
import 'settings_controller.dart';
import 'study_controller.dart';

typedef _Op = EngineResult Function(
    TimerState state, TimerSettings settings, DateTime now);

/// Runs the timer: applies the engine's rules, saves state, records finished
/// sessions and keeps notifications, blocking, noise and screen in sync.
class TimerController extends ChangeNotifier with WidgetsBindingObserver {
  TimerController({
    required this._repo,
    required this._settings,
    required this._history,
    required this._study,
    required this._alerts,
    required this._control,
    required this._noise,
    required this._screenAwake,
    required TimerState initialState,
    DateTime Function()? clock,
    this.engine = const PomodoroEngine(),
    this._tickInterval = const Duration(milliseconds: 250),
  })  : _state = initialState,
        _clock = clock ?? DateTime.now;

  final PomodoroEngine engine;
  final AppRepository _repo;
  final SettingsController _settings;
  final HistoryController _history;
  final StudyController _study;
  final TimerAlerts _alerts;
  final NotificationControl _control;
  final NoisePlayer _noise;
  final ScreenAwake _screenAwake;
  final DateTime Function() _clock;
  final Duration _tickInterval;
  final _uuid = const Uuid();

  TimerState _state;
  Timer? _ticker;
  bool _foreground = true;
  bool _initialized = false;
  Future<void> _queue = Future.value();

  TimerState get state => _state;
  TimerSettings get settings => _settings.value;
  DateTime now() => _clock();

  Duration get remaining => _state.remainingAt(now());
  double get progress => _state.progressAt(now());

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    WidgetsBinding.instance.addObserver(this);
    _settings.addListener(_onSettingsChanged);
    _study.addListener(_onStudyChanged);
    try {
      await _alerts.init((action) => handleAction(action));
    } catch (e) {
      debugPrint('Timer alerts init failed: $e');
    }
    await resync();
    final action = _alerts.takeLaunchAction();
    if (action != null) await handleAction(action);
  }

  @override
  void dispose() {
    if (_initialized) {
      WidgetsBinding.instance.removeObserver(this);
      _settings.removeListener(_onSettingsChanged);
      _study.removeListener(_onStudyChanged);
    }
    _ticker?.cancel();
    super.dispose();
  }

  // --- Actions --------------------------------------------------------------

  Future<void> start() => _run(engine.start);
  Future<void> pause() => _run(engine.pause);
  Future<void> toggle() => _state.isRunning ? pause() : start();
  Future<void> skip() => _run(engine.skip);
  Future<void> reset() => _run(engine.reset);
  Future<void> resetCycle() => _run(engine.resetCycle);

  Future<void> switchTo(Phase phase) =>
      _run((st, s, now) => engine.switchTo(phase, st, s, now));

  /// Catches up with the clock and re-applies settings.
  Future<void> resync() => _run(
      (st, s, now) => engine.reconcile(engine.applySettings(st, s), s, now));

  /// Sets what you are studying (recorded with the focus session).
  Future<void> select({String? subjectId, String? taskId}) =>
      _run((st, s, now) {
        final r = engine.reconcile(st, s, now);
        return EngineResult(
          r.state.copyWith(subjectId: subjectId, taskId: taskId),
          r.finished,
        );
      });

  /// Handles a button tapped on a timer notification.
  Future<void> handleAction(String action) async {
    switch (action) {
      case TimerAction.pause:
        await pause();
      case TimerAction.resume || TimerAction.start:
        await start();
      case TimerAction.skip:
        await skip();
      case TimerAction.reset:
        await reset();
    }
  }

  // --- Internals ------------------------------------------------------------

  Future<void> _run(_Op op) {
    final result = op(_state, _settings.value, now());
    _state = result.state;
    _updateTicker();
    notifyListeners();
    _queue = _queue
        .then((_) => _afterChange(result.finished))
        .catchError((Object e, StackTrace s) {
      debugPrint('Timer side effects failed: $e\n$s');
    });
    return _queue;
  }

  Future<void> _afterChange(List<FocusResult> finished) async {
    await _record(finished);
    await _repo.saveTimerState(_state);
    await _syncSideEffects();
  }

  Future<void> _record(List<FocusResult> finished) async {
    if (finished.isEmpty) return;
    await _history.addAll([
      for (final f in finished)
        FocusSession(
          id: _uuid.v4(),
          startedAt: f.startedAt,
          endedAt: f.endedAt,
          planned: f.planned,
          focused: f.focused,
          completed: f.completed,
          subjectId: f.subjectId,
          taskId: f.taskId,
        ),
    ]);
    for (final f in finished) {
      if (f.completed && f.taskId != null) {
        await _study.recordPomodoro(f.taskId!);
      }
    }
  }

  Future<void> _syncSideEffects() async {
    final s = _settings.value;
    final st = _state;
    final focusRunning = st.isRunning && st.phase == Phase.focus;
    await _guard('alerts', () {
      return _alerts.sync(
        state: st,
        settings: s,
        plan: engine.plan(st, s),
        subjectName: _study.subjectById(st.subjectId)?.name,
      );
    });
    await _guard('blocking', () {
      return _control.setFocusWindows(
          s.blockDuringFocus ? engine.focusWindows(st, s) : const []);
    });
    await _guard('noise', () {
      return focusRunning ? _noise.play(s.noise, s.noiseVolume) : _noise.stop();
    });
    await _guard('screen', () => _screenAwake.set(focusRunning && s.keepScreenOn));
  }

  Future<void> _guard(String what, Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      debugPrint('Timer $what sync failed: $e');
    }
  }

  void _updateTicker() {
    final wanted = _state.isRunning && _foreground;
    if (wanted) {
      _ticker ??= Timer.periodic(_tickInterval, (_) => _onTick());
    } else {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  void _onTick() {
    final end = _state.endAt;
    if (_state.isRunning && end != null && !now().isBefore(end)) {
      resync();
    } else {
      notifyListeners();
    }
  }

  void _onSettingsChanged() => resync();

  void _onStudyChanged() {
    final st = _state;
    final taskGone = st.taskId != null && _study.taskById(st.taskId) == null;
    final subjectGone =
        st.subjectId != null && _study.subjectById(st.subjectId) == null;
    if (taskGone || subjectGone) {
      select(
        subjectId: subjectGone ? null : st.subjectId,
        taskId: taskGone ? null : st.taskId,
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (foreground == _foreground) return;
    _foreground = foreground;
    if (foreground) {
      resync();
    } else {
      _updateTicker();
    }
  }
}
