import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatting.dart';
import '../../models/study.dart';
import '../../state/settings_controller.dart';
import '../../state/study_controller.dart';
import '../../state/timer_controller.dart';
import '../navigation.dart';
import '../widgets/common.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  /// Selected subject filter; null shows all tasks.
  String? _filter;

  @override
  Widget build(BuildContext context) {
    final study = context.watch<StudyController>();
    final currentTask =
        context.select<TimerController, String?>((t) => t.state.taskId);
    if (_filter != null && study.subjectById(_filter) == null) _filter = null;
    final tasks =
        study.tasks.where((t) => _filter == null || t.subjectId == _filter);
    final open = tasks.where((t) => !t.done).toList();
    final done = tasks.where((t) => t.done).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tasks'),
        actions: [
          IconButton(
            tooltip: 'Subjects',
            icon: const Icon(Icons.category_outlined),
            onPressed: () => _showSubjects(context),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showTaskEditor(context, subjectId: _filter),
        icon: const Icon(Icons.add),
        label: const Text('New task'),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              children: [
                ChoiceChip(
                  label: const Text('All'),
                  selected: _filter == null,
                  onSelected: (_) => setState(() => _filter = null),
                ),
                for (final s in study.subjects) ...[
                  const SizedBox(width: 8),
                  ChoiceChip(
                    avatar: SubjectDot(color: s.color),
                    label: Text(s.name),
                    selected: _filter == s.id,
                    onSelected: (_) => setState(() => _filter = s.id),
                  ),
                ],
                const SizedBox(width: 8),
                ActionChip(
                  avatar: const Icon(Icons.add, size: 18),
                  label: const Text('Subject'),
                  onPressed: () async {
                    final name = await promptText(context,
                        title: 'New subject', hint: 'e.g. Biology', action: 'Add');
                    if (name != null) {
                      final s = await study.addSubject(name);
                      if (mounted) setState(() => _filter = s.id);
                    }
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: open.isEmpty && done.isEmpty
                ? ListView(
                    children: const [
                      EmptyState(
                        icon: Icons.checklist,
                        title: 'Plan what to study',
                        message: 'Add tasks with how many pomodoros you think '
                            'they need. Pick one on the Timer to track it.',
                      ),
                    ],
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                    children: [
                      for (final t in open)
                        _TaskTile(task: t, current: t.id == currentTask),
                      if (done.isNotEmpty)
                        Card(
                          margin: const EdgeInsets.only(top: 8),
                          child: ExpansionTile(
                            shape: const Border(),
                            title: Text('Done (${done.length})'),
                            trailing: TextButton(
                              onPressed: () => study.clearDone(),
                              child: const Text('Clear'),
                            ),
                            children: [
                              for (final t in done)
                                _TaskTile(task: t, current: false, flat: true),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  void _showSubjects(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _SubjectsSheet(),
    );
  }
}

class _TaskTile extends StatelessWidget {
  const _TaskTile({required this.task, required this.current, this.flat = false});

  final StudyTask task;
  final bool current;
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final study = context.read<StudyController>();
    final subject = study.subjectById(task.subjectId);
    final theme = Theme.of(context);
    final progress =
        '${task.completedPomodoros} of ${task.estimatedPomodoros} pomodoros';

    final tile = ListTile(
      contentPadding: const EdgeInsets.only(left: 4, right: 8),
      leading: Checkbox(
        value: task.done,
        onChanged: (v) => study.setDone(task.id, v ?? false),
      ),
      title: Text(
        task.title,
        style: task.done
            ? TextStyle(
                decoration: TextDecoration.lineThrough,
                color: theme.colorScheme.onSurfaceVariant)
            : null,
      ),
      subtitle: Row(
        children: [
          if (subject != null) ...[
            SubjectDot(color: subject.color, size: 8),
            const SizedBox(width: 6),
            Flexible(
              child: Text(subject.name,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            const Text(' · '),
          ],
          Text(progress),
        ],
      ),
      trailing: task.done
          ? null
          : current
              ? Chip(
                  label: const Text('Studying'),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: theme.colorScheme.secondaryContainer,
                  labelStyle:
                      TextStyle(color: theme.colorScheme.onSecondaryContainer),
                  side: BorderSide.none,
                )
              : IconButton(
                  tooltip: 'Study this',
                  icon: const Icon(Icons.play_circle_outline),
                  onPressed: () {
                    context
                        .read<TimerController>()
                        .select(subjectId: task.subjectId, taskId: task.id);
                    context.read<AppNavigation>().goTo(AppTab.timer);
                  },
                ),
      onTap: () => showTaskEditor(context, task: task),
    );

    return Dismissible(
      key: ValueKey(task.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        color: theme.colorScheme.errorContainer,
        child: Icon(Icons.delete_outline,
            color: theme.colorScheme.onErrorContainer),
      ),
      onDismissed: (_) => _delete(context),
      child: flat
          ? tile
          : Card(margin: const EdgeInsets.only(bottom: 8), child: tile),
    );
  }

  void _delete(BuildContext context) {
    final study = context.read<StudyController>();
    final messenger = ScaffoldMessenger.of(context);
    final index = study.indexOfTask(task.id);
    study.deleteTask(task.id);
    messenger.showSnackBar(SnackBar(
      content: Text('Deleted "${task.title}"'),
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () => study.restoreTask(task, index),
      ),
    ));
  }
}

/// Adds a task, or edits [task].
Future<void> showTaskEditor(BuildContext context,
    {StudyTask? task, String? subjectId}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => _TaskEditor(task: task, subjectId: subjectId),
  );
}

class _TaskEditor extends StatefulWidget {
  const _TaskEditor({this.task, this.subjectId});

  final StudyTask? task;
  final String? subjectId;

  @override
  State<_TaskEditor> createState() => _TaskEditorState();
}

class _TaskEditorState extends State<_TaskEditor> {
  late final TextEditingController _title =
      TextEditingController(text: widget.task?.title ?? '');
  late String? _subjectId = widget.task?.subjectId ?? widget.subjectId;
  late int _estimate = widget.task?.estimatedPomodoros ?? 2;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final study = context.watch<StudyController>();
    final focusMinutes =
        context.select<SettingsController, int>((s) => s.value.focusMinutes);
    final theme = Theme.of(context);
    final editing = widget.task != null;
    if (_subjectId != null && study.subjectById(_subjectId) == null) {
      _subjectId = null;
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
          16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(editing ? 'Edit task' : 'New task',
              style: theme.textTheme.titleLarge),
          const SizedBox(height: 16),
          TextField(
            controller: _title,
            autofocus: !editing,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'What do you need to do?',
              hintText: 'e.g. Read chapter 3',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String?>(
            initialValue: _subjectId,
            decoration: const InputDecoration(
              labelText: 'Subject',
              border: OutlineInputBorder(),
            ),
            items: [
              const DropdownMenuItem(value: null, child: Text('No subject')),
              for (final s in study.subjects)
                DropdownMenuItem(
                  value: s.id,
                  child: Row(children: [
                    SubjectDot(color: s.color),
                    const SizedBox(width: 8),
                    Text(s.name),
                  ]),
                ),
            ],
            onChanged: (v) => setState(() => _subjectId = v),
          ),
          const SizedBox(height: 8),
          StepperTile(
            title: 'Estimated pomodoros',
            subtitle: 'About ${formatMinutes(Duration(minutes: _estimate * focusMinutes))} '
                'of focus',
            value: _estimate,
            min: 1,
            max: 20,
            onChanged: (v) => setState(() => _estimate = v),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (editing)
                TextButton.icon(
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Delete'),
                  style: TextButton.styleFrom(
                      foregroundColor: theme.colorScheme.error),
                  onPressed: () {
                    study.deleteTask(widget.task!.id);
                    Navigator.pop(context);
                  },
                ),
              const Spacer(),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: _save, child: const Text('Save')),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    final study = context.read<StudyController>();
    final task = widget.task;
    Navigator.pop(context);
    if (task == null) {
      await study.addTask(title, subjectId: _subjectId, estimate: _estimate);
    } else {
      await study.updateTask(task.copyWith(
        title: title,
        subjectId: _subjectId,
        estimatedPomodoros: _estimate,
      ));
    }
  }
}

class _SubjectsSheet extends StatelessWidget {
  const _SubjectsSheet();

  @override
  Widget build(BuildContext context) {
    final study = context.watch<StudyController>();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Subjects', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          if (study.subjects.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'No subjects yet. Add the things you study, like Math or History.',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final s in study.subjects)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: PopupMenuButton<int>(
                      tooltip: 'Color',
                      onSelected: (c) => study.updateSubject(s.copyWith(color: c)),
                      itemBuilder: (_) => [
                        for (final c in Subject.palette)
                          PopupMenuItem(value: c, child: SubjectDot(color: c, size: 20)),
                      ],
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: SubjectDot(color: s.color, size: 24),
                      ),
                    ),
                    title: Text(s.name),
                    onTap: () async {
                      final name = await promptText(context,
                          title: 'Rename subject', initial: s.name);
                      if (name != null) await study.updateSubject(s.copyWith(name: name));
                    },
                    trailing: IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        final ok = await confirm(
                          context,
                          title: 'Delete "${s.name}"?',
                          message: 'Its tasks stay, without a subject. '
                              'Past sessions keep their time.',
                          action: 'Delete',
                          destructive: true,
                        );
                        if (ok) await study.deleteSubject(s.id);
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            icon: const Icon(Icons.add),
            label: const Text('Add subject'),
            onPressed: () async {
              final name = await promptText(context,
                  title: 'New subject', hint: 'e.g. Math', action: 'Add');
              if (name != null) await study.addSubject(name);
            },
          ),
        ],
      ),
    );
  }
}
