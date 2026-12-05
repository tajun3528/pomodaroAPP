import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/study_controller.dart';
import '../../state/timer_controller.dart';
import '../navigation.dart';
import 'common.dart';

/// Bottom sheet for choosing the subject and task of the next focus session.
Future<void> showStudyPicker(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => const _StudyPicker(),
    );

class _StudyPicker extends StatefulWidget {
  const _StudyPicker();

  @override
  State<_StudyPicker> createState() => _StudyPickerState();
}

class _StudyPickerState extends State<_StudyPicker> {
  String? _subjectId;
  String? _taskId;

  @override
  void initState() {
    super.initState();
    final state = context.read<TimerController>().state;
    _subjectId = state.subjectId;
    _taskId = state.taskId;
  }

  @override
  Widget build(BuildContext context) {
    final study = context.watch<StudyController>();
    final theme = Theme.of(context);
    final tasks = study.tasks
        .where((t) => !t.done && (_subjectId == null || t.subjectId == _subjectId))
        .toList();

    return Padding(
      padding: EdgeInsets.fromLTRB(
          16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('What are you studying?', style: theme.textTheme.titleLarge),
          const SizedBox(height: 16),
          Text('Subject', style: theme.textTheme.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('None'),
                selected: _subjectId == null,
                onSelected: (_) => setState(() => _subjectId = null),
              ),
              for (final s in study.subjects)
                ChoiceChip(
                  avatar: SubjectDot(color: s.color),
                  label: Text(s.name),
                  selected: _subjectId == s.id,
                  onSelected: (_) => setState(() {
                    _subjectId = s.id;
                    final task = study.taskById(_taskId);
                    if (task != null && task.subjectId != s.id) _taskId = null;
                  }),
                ),
              ActionChip(
                avatar: const Icon(Icons.add, size: 18),
                label: const Text('New subject'),
                onPressed: _addSubject,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text('Task', style: theme.textTheme.labelLarge),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                _Choice(
                  selected: _taskId == null,
                  title: 'No specific task',
                  onTap: () => setState(() => _taskId = null),
                ),
                for (final t in tasks)
                  _Choice(
                    selected: _taskId == t.id,
                    title: t.title,
                    subtitle:
                        '${t.completedPomodoros} of ${t.estimatedPomodoros} pomodoros',
                    onTap: () => setState(() {
                      _taskId = t.id;
                      _subjectId = t.subjectId ?? _subjectId;
                    }),
                  ),
                if (tasks.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      _subjectId == null
                          ? 'No open tasks yet.'
                          : 'No open tasks for this subject.',
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              TextButton(
                onPressed: () {
                  final nav = context.read<AppNavigation>();
                  Navigator.pop(context);
                  nav.goTo(AppTab.tasks);
                },
                child: const Text('Manage tasks'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: () {
                  context
                      .read<TimerController>()
                      .select(subjectId: _subjectId, taskId: _taskId);
                  Navigator.pop(context);
                },
                child: const Text('Done'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _addSubject() async {
    final study = context.read<StudyController>();
    final name = await promptText(context,
        title: 'New subject', hint: 'e.g. Math', action: 'Add');
    if (name == null) return;
    final subject = await study.addSubject(name);
    if (mounted) setState(() => _subjectId = subject.id);
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.selected,
    required this.title,
    required this.onTap,
    this.subtitle,
  });

  final bool selected;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
        color: selected ? Theme.of(context).colorScheme.primary : null,
      ),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      selected: selected,
      onTap: onTap,
    );
  }
}
