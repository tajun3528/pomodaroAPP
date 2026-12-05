import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatting.dart';
import '../../models/phase.dart';
import '../../models/timer_settings.dart';
import '../../models/timer_state.dart';
import '../../services/timer_alerts.dart';
import '../../state/history_controller.dart';
import '../../state/settings_controller.dart';
import '../../state/study_controller.dart';
import '../../state/timer_controller.dart';
import '../navigation.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/study_mode_card.dart';
import '../widgets/study_picker.dart';
import '../widgets/timer_ring.dart';

class TimerScreen extends StatelessWidget {
  const TimerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final timer = context.watch<TimerController>();
    final st = timer.state;
    final palette = PhasePalette.of(context, st.phase);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Study Pomodoro'),
        actions: [
          const _NoiseButton(),
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (value) {
              if (value == 'set') _startNewSet(context);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'set', child: Text('Start a new set')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          _PhaseSelector(state: st),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final size = math.min(constraints.maxWidth * 0.8, 320.0);
              return Center(
                child: TimerRing(
                  size: size,
                  progress: timer.progress,
                  color: palette.primary,
                  trackColor: palette.primary.withValues(alpha: 0.16),
                  label: st.phase.label,
                  time: formatCountdown(timer.remaining),
                  caption: _caption(st),
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          CycleDots(
            total: timer.settings.longBreakEvery,
            done: st.cycleCount,
            inProgress: st.phase == Phase.focus && !st.isIdle,
            color: PhasePalette.of(context, Phase.focus).primary,
          ),
          const SizedBox(height: 20),
          _Controls(state: st, palette: palette),
          const SizedBox(height: 24),
          const _StudyingCard(),
          const SizedBox(height: 12),
          const _TodayCard(),
          const SizedBox(height: 12),
          const StudyModeCard(),
        ],
      ),
    );
  }

  static String _caption(TimerState st) {
    if (st.isRunning && st.endAt != null) {
      return 'Ends at ${formatClock(st.endAt!)}';
    }
    if (st.isPaused) return 'Paused';
    return st.phase == Phase.focus ? 'Ready to focus' : 'Ready for a break';
  }

  Future<void> _startNewSet(BuildContext context) async {
    final timer = context.read<TimerController>();
    final ok = timer.state.isIdle && timer.state.cycleCount == 0 ||
        await confirm(
          context,
          title: 'Start a new set?',
          message: 'The timer goes back to focus and the dots to zero. '
              'Time you already focused is kept in your history.',
          action: 'Start new set',
        );
    if (ok) await timer.resetCycle();
  }
}

class _PhaseSelector extends StatelessWidget {
  const _PhaseSelector({required this.state});

  final TimerState state;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<Phase>(
      showSelectedIcon: false,
      segments: [
        for (final p in Phase.values)
          ButtonSegment(value: p, label: Text(p.label)),
      ],
      selected: {state.phase},
      onSelectionChanged: (selection) async {
        final phase = selection.first;
        final timer = context.read<TimerController>();
        if (phase == state.phase) return;
        if (!state.isIdle) {
          final ok = await confirm(
            context,
            title: 'Switch to ${phase.label.toLowerCase()}?',
            message:
                'This stops the current ${state.phase.label.toLowerCase()}.',
            action: 'Switch',
          );
          if (!ok) return;
        }
        await timer.switchTo(phase);
      },
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.state, required this.palette});

  final TimerState state;
  final ColorScheme palette;

  @override
  Widget build(BuildContext context) {
    final timer = context.read<TimerController>();
    final label = state.isRunning
        ? 'Pause'
        : state.isPaused
            ? 'Resume'
            : 'Start';
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton.filledTonal(
          tooltip: 'Reset',
          iconSize: 28,
          onPressed: state.isIdle ? null : timer.reset,
          icon: const Icon(Icons.replay),
        ),
        const SizedBox(width: 20),
        SizedBox(
          width: 168,
          height: 64,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: palette.primary,
              foregroundColor: palette.onPrimary,
              textStyle: Theme.of(context).textTheme.titleMedium,
            ),
            onPressed: () => _primary(context),
            icon: Icon(state.isRunning ? Icons.pause : Icons.play_arrow),
            label: Text(label),
          ),
        ),
        const SizedBox(width: 20),
        IconButton.filledTonal(
          tooltip: state.phase == Phase.focus ? 'Skip to break' : 'Skip to focus',
          iconSize: 28,
          onPressed: timer.skip,
          icon: const Icon(Icons.skip_next),
        ),
      ],
    );
  }

  Future<void> _primary(BuildContext context) async {
    final timer = context.read<TimerController>();
    if (!timer.state.isRunning) {
      // Ask for notification permission the first time it matters, so the
      // end-of-session alarm can ring.
      final alerts = context.read<TimerAlerts>();
      if (!await alerts.areEnabled()) await alerts.requestPermission();
    }
    await timer.toggle();
  }
}

class _NoiseButton extends StatelessWidget {
  const _NoiseButton();

  @override
  Widget build(BuildContext context) {
    final noise =
        context.select<SettingsController, NoiseType>((s) => s.value.noise);
    return PopupMenuButton<NoiseType>(
      tooltip: 'Background noise',
      icon: Icon(noise == NoiseType.off
          ? Icons.headphones_outlined
          : Icons.headphones),
      initialValue: noise,
      onSelected: (n) =>
          context.read<SettingsController>().update((s) => s.copyWith(noise: n)),
      itemBuilder: (_) => [
        for (final n in NoiseType.values)
          CheckedPopupMenuItem(value: n, checked: n == noise, child: Text(n.label)),
      ],
    );
  }
}

class _StudyingCard extends StatelessWidget {
  const _StudyingCard();

  @override
  Widget build(BuildContext context) {
    final (subjectId, taskId) = context.select<TimerController, (String?, String?)>(
        (t) => (t.state.subjectId, t.state.taskId));
    final study = context.watch<StudyController>();
    final subject = study.subjectById(subjectId);
    final task = study.taskById(taskId);

    final String title;
    final String subtitle;
    if (task != null) {
      title = task.title;
      subtitle = '${subject?.name ?? 'No subject'} · '
          '${task.completedPomodoros} of ${task.estimatedPomodoros} pomodoros';
    } else if (subject != null) {
      title = subject.name;
      subtitle = 'Tap to pick a task too';
    } else {
      title = 'What are you studying?';
      subtitle = 'Pick a subject or task to track your time';
    }

    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
        leading: SubjectDot(
            color: subject?.color, size: 36, icon: Icons.menu_book_outlined),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: const Icon(Icons.expand_more),
        onTap: () => showStudyPicker(context),
      ),
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard();

  @override
  Widget build(BuildContext context) {
    final history = context.watch<HistoryController>();
    final goal =
        context.select<SettingsController, int>((s) => s.value.dailyGoal);
    final theme = Theme.of(context);
    final now = DateTime.now();
    final today = history.stats.dayTotal(now);
    final streak = history.stats.streak(now, goal);
    final reached = today.pomodoros >= goal;

    return Card(
      child: InkWell(
        onTap: () => context.read<AppNavigation>().goTo(AppTab.stats),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('Today', style: theme.textTheme.titleMedium),
                  const Spacer(),
                  if (streak.current > 0)
                    Text('🔥 ${plural(streak.current, 'day')} in a row',
                        style: theme.textTheme.labelLarge),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${today.pomodoros} of $goal pomodoros · ${formatMinutes(today.focus)} focused',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: (today.pomodoros / goal).clamp(0.0, 1.0),
                  minHeight: 8,
                  color: ChartColors.of(context).bar,
                  backgroundColor: ChartColors.of(context).track,
                ),
              ),
              if (reached) ...[
                const SizedBox(height: 8),
                Text('Daily goal reached. Great work!',
                    style: theme.textTheme.bodySmall),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
