import 'package:flutter_test/flutter_test.dart';
import 'package:study_pomodoro/core/pomodoro_engine.dart';
import 'package:study_pomodoro/models/phase.dart';
import 'package:study_pomodoro/models/phone.dart';
import 'package:study_pomodoro/models/timer_settings.dart';
import 'package:study_pomodoro/models/timer_state.dart';

void main() {
  const engine = PomodoroEngine();
  const settings = TimerSettings(); // 25 / 5 / 15, long break after 4
  final t0 = DateTime(2026, 12, 1, 9);
  DateTime at(int minutes) => t0.add(Duration(minutes: minutes));
  TimerState fresh([TimerSettings s = settings]) => TimerState.initial(s);

  /// Starts and completes [n] focus sessions (taking each break manually).
  TimerState afterFocusSessions(int n, TimerSettings s) {
    var st = fresh(s);
    var now = t0;
    for (var i = 0; i < n; i++) {
      st = engine.start(st, s, now).state; // focus
      now = st.endAt!;
      st = engine.reconcile(st, s, now).state; // -> break (idle)
      if (i < n - 1) {
        st = engine.start(st, s, now).state; // break
        now = st.endAt!;
        st = engine.reconcile(st, s, now).state; // -> focus (idle)
      }
    }
    return st;
  }

  group('start / pause / resume', () {
    test('start runs the focus phase for 25 minutes', () {
      final st = engine.start(fresh(), settings, t0).state;
      expect(st.status, TimerStatus.running);
      expect(st.phase, Phase.focus);
      expect(st.endAt, at(25));
      expect(st.phaseStartedAt, t0);
      expect(st.remainingAt(at(10)), const Duration(minutes: 15));
    });

    test('pausing keeps the time left; resuming continues from it', () {
      var st = engine.start(fresh(), settings, t0).state;
      st = engine.pause(st, settings, at(10)).state;
      expect(st.status, TimerStatus.paused);
      expect(st.endAt, isNull);
      expect(st.remainingAt(at(50)), const Duration(minutes: 15));

      st = engine.start(st, settings, at(30)).state;
      expect(st.endAt, at(45));
      expect(st.phaseStartedAt, t0, reason: 'the phase keeps its first start');
    });

    test('pause time does not count as focus', () {
      var st = engine.start(fresh(), settings, t0).state;
      st = engine.pause(st, settings, at(10)).state;
      st = engine.start(st, settings, at(40)).state;
      final r = engine.reset(st, settings, at(45));
      expect(r.finished.single.focused, const Duration(minutes: 15));
      expect(r.finished.single.completed, isFalse);
    });
  });

  group('completing phases', () {
    test('a finished focus session is recorded and a short break follows', () {
      final st = engine.start(fresh(), settings, t0).state;
      final r = engine.reconcile(st, settings, at(25));
      expect(r.finished, hasLength(1));
      final f = r.finished.single;
      expect(f.completed, isTrue);
      expect(f.startedAt, t0);
      expect(f.endedAt, at(25));
      expect(f.focused, const Duration(minutes: 25));
      expect(r.state.phase, Phase.shortBreak);
      expect(r.state.status, TimerStatus.idle, reason: 'auto-start is off');
      expect(r.state.cycleCount, 1);
    });

    test('the 4th focus session leads to a long break, then a new set', () {
      var st = afterFocusSessions(4, settings);
      expect(st.phase, Phase.longBreak);
      expect(st.cycleCount, 4);

      st = engine.start(st, settings, at(500)).state;
      final r = engine.reconcile(st, settings, at(515));
      expect(r.state.phase, Phase.focus);
      expect(r.state.cycleCount, 0);
      expect(r.finished, isEmpty, reason: 'breaks are not logged');
    });

    test('nothing changes before the end time', () {
      final st = engine.start(fresh(), settings, t0).state;
      final r = engine.reconcile(st, settings, at(24));
      expect(r.state.phase, Phase.focus);
      expect(r.finished, isEmpty);
    });
  });

  group('auto-start and catching up', () {
    test('a break starts by itself right when focus ends', () {
      final s = settings.copyWith(autoStartBreaks: true);
      final st = engine.start(fresh(s), s, t0).state;
      final r = engine.reconcile(st, s, at(27));
      expect(r.state.phase, Phase.shortBreak);
      expect(r.state.status, TimerStatus.running);
      expect(r.state.phaseStartedAt, at(25));
      expect(r.state.endAt, at(30));
    });

    test('hours later, a fully automatic set is caught up and stops after '
        'the long break', () {
      final s = settings.copyWith(autoStartBreaks: true, autoStartFocus: true);
      final st = engine.start(fresh(s), s, t0).state;
      final r = engine.reconcile(st, s, at(600));
      // f1 0-25, b 25-30, f2 30-55, b 55-60, f3 60-85, b 85-90, f4 90-115,
      // long break 115-130, then focus waits.
      expect(r.finished.where((f) => f.completed), hasLength(4));
      expect(r.finished.map((f) => f.endedAt), [at(25), at(55), at(85), at(115)]);
      expect(r.state.phase, Phase.focus);
      expect(r.state.status, TimerStatus.idle);
      expect(r.state.cycleCount, 0);
    });
  });

  group('skip, reset, switch', () {
    test('skipping focus early logs it as incomplete and does not count it', () {
      final st = engine.start(fresh(), settings, t0).state;
      final r = engine.skip(st, settings, at(10));
      expect(r.finished.single.completed, isFalse);
      expect(r.finished.single.focused, const Duration(minutes: 10));
      expect(r.state.phase, Phase.shortBreak);
      expect(r.state.cycleCount, 0);
      expect(r.state.status, TimerStatus.idle);
    });

    test('skipping a focus that never started logs nothing', () {
      final r = engine.skip(fresh(), settings, t0);
      expect(r.finished, isEmpty);
      expect(r.state.phase, Phase.shortBreak);
    });

    test('skipping a break goes to focus', () {
      final st = afterFocusSessions(1, settings);
      final r = engine.skip(st, settings, at(100));
      expect(r.state.phase, Phase.focus);
      expect(r.finished, isEmpty);
    });

    test('reset puts the phase back to full length, stopped', () {
      final st = engine.start(fresh(), settings, t0).state;
      final r = engine.reset(st, settings, at(5));
      expect(r.state.status, TimerStatus.idle);
      expect(r.state.phase, Phase.focus);
      expect(r.state.remaining, const Duration(minutes: 25));
      expect(r.state.phaseStartedAt, isNull);
      expect(r.finished.single.focused, const Duration(minutes: 5));
    });

    test('less than a minute of focus is not logged', () {
      final st = engine.start(fresh(), settings, t0).state;
      final r = engine.reset(st, settings, t0.add(const Duration(seconds: 40)));
      expect(r.finished, isEmpty);
    });

    test('switching to a long break stops focus and logs it', () {
      final st = engine.start(fresh(), settings, t0).state;
      final r = engine.switchTo(Phase.longBreak, st, settings, at(12));
      expect(r.state.phase, Phase.longBreak);
      expect(r.state.status, TimerStatus.idle);
      expect(r.state.remaining, const Duration(minutes: 15));
      expect(r.finished.single.focused, const Duration(minutes: 12));
    });

    test('a new set starts at focus with no completed sessions', () {
      final st = afterFocusSessions(2, settings);
      final r = engine.resetCycle(st, settings, at(200));
      expect(r.state.phase, Phase.focus);
      expect(r.state.cycleCount, 0);
      expect(r.state.isIdle, isTrue);
    });
  });

  group('settings changes', () {
    test('apply right away to a phase that has not started', () {
      final s = settings.copyWith(focusMinutes: 50);
      final st = engine.applySettings(fresh(), s);
      expect(st.remaining, const Duration(minutes: 50));
      expect(st.phaseDuration, const Duration(minutes: 50));
    });

    test('a running phase keeps its length', () {
      final st = engine.start(fresh(), settings, t0).state;
      final changed =
          engine.applySettings(st, settings.copyWith(focusMinutes: 50));
      expect(changed.endAt, at(25));
    });

    test('test mode turns minutes into seconds', () {
      final s = settings.copyWith(testMode: true);
      final st = engine.start(fresh(s), s, t0).state;
      expect(st.endAt, t0.add(const Duration(seconds: 25)));
    });
  });

  group('planning ahead', () {
    test('without auto-start only the current end is planned', () {
      final st = engine.start(fresh(), settings, t0).state;
      final plan = engine.plan(st, settings);
      expect(plan, hasLength(1));
      expect(plan.single.at, at(25));
      expect(plan.single.next, Phase.shortBreak);
      expect(plan.single.nextAutoStarts, isFalse);
    });

    test('with auto-start breaks, the break end is planned too', () {
      final s = settings.copyWith(autoStartBreaks: true);
      final st = engine.start(fresh(s), s, t0).state;
      final plan = engine.plan(st, s);
      expect(plan.map((b) => b.at), [at(25), at(30)]);
      expect(plan.first.nextAutoStarts, isTrue);
      expect(plan.first.nextEndsAt, at(30));
      expect(plan.last.next, Phase.focus);
      expect(plan.last.nextAutoStarts, isFalse);
    });

    test('nothing is planned while paused or stopped', () {
      var st = engine.start(fresh(), settings, t0).state;
      st = engine.pause(st, settings, at(3)).state;
      expect(engine.plan(st, settings), isEmpty);
      expect(engine.focusWindows(st, settings), isEmpty);
      expect(engine.plan(fresh(), settings), isEmpty);
    });

    test('the focus window starts at the latest resume', () {
      var st = engine.start(fresh(), settings, t0).state;
      st = engine.pause(st, settings, at(10)).state;
      st = engine.start(st, settings, at(20)).state;
      expect(engine.focusWindows(st, settings), [TimeWindow(at(20), at(35))]);
    });

    test('auto-started focus sessions get their own windows', () {
      final s = settings.copyWith(autoStartBreaks: true, autoStartFocus: true);
      final st = engine.start(fresh(s), s, t0).state;
      expect(engine.focusWindows(st, s), [
        TimeWindow(at(0), at(25)),
        TimeWindow(at(30), at(55)),
        TimeWindow(at(60), at(85)),
        TimeWindow(at(90), at(115)),
      ]);
    });
  });

  group('saving', () {
    test('timer state survives a JSON round trip', () {
      var st = engine.start(fresh(), settings, t0).state;
      st = st.copyWith(subjectId: 'math', taskId: 'ch3', cycleCount: 2);
      final back = TimerState.fromJson(st.toJson())!;
      expect(back.phase, st.phase);
      expect(back.status, st.status);
      expect(back.endAt, st.endAt);
      expect(back.phaseStartedAt, st.phaseStartedAt);
      expect(back.remaining, st.remaining);
      expect(back.cycleCount, 2);
      expect(back.subjectId, 'math');
      expect(back.taskId, 'ch3');
    });

    test('a running state without an end time is rejected', () {
      final json = engine.start(fresh(), settings, t0).state.toJson()
        ..['endAt'] = null;
      expect(TimerState.fromJson(json), isNull);
    });

    test('settings are clamped to safe ranges when loaded', () {
      final s = TimerSettings.fromJson(
          {'focusMinutes': 0, 'longBreakEvery': 99, 'noise': 'unknown'});
      expect(s.focusMinutes, 1);
      expect(s.longBreakEvery, TimerSettings.longBreakEveryRange.max);
      expect(s.noise, NoiseType.off);
      expect(TimerSettings.fromJson(settings.toJson()), settings);
    });
  });
}
