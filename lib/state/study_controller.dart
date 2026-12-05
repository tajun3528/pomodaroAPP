import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../data/app_repository.dart';
import '../models/study.dart';

/// Subjects and tasks.
class StudyController extends ChangeNotifier {
  StudyController(this._repo, List<Subject> subjects, List<StudyTask> tasks)
      : _subjects = subjects,
        _tasks = tasks;

  final AppRepository _repo;
  final _uuid = const Uuid();
  List<Subject> _subjects;
  List<StudyTask> _tasks;

  List<Subject> get subjects => List.unmodifiable(_subjects);
  List<StudyTask> get tasks => List.unmodifiable(_tasks);

  Subject? subjectById(String? id) =>
      id == null ? null : _subjects.where((s) => s.id == id).firstOrNull;

  StudyTask? taskById(String? id) =>
      id == null ? null : _tasks.where((t) => t.id == id).firstOrNull;

  Future<Subject> addSubject(String name) async {
    final used = _subjects.map((s) => s.color).toSet();
    final color = Subject.palette.firstWhere(
      (c) => !used.contains(c),
      orElse: () => Subject.palette[_subjects.length % Subject.palette.length],
    );
    final subject = Subject(id: _uuid.v4(), name: name.trim(), color: color);
    _subjects = [..._subjects, subject];
    await _saveSubjects();
    return subject;
  }

  Future<void> updateSubject(Subject subject) async {
    _subjects = [
      for (final s in _subjects) s.id == subject.id ? subject : s,
    ];
    await _saveSubjects();
  }

  /// Deletes a subject; its tasks stay, without a subject.
  Future<void> deleteSubject(String id) async {
    _subjects = _subjects.where((s) => s.id != id).toList();
    _tasks = [
      for (final t in _tasks) t.subjectId == id ? t.copyWith(subjectId: null) : t,
    ];
    await _saveSubjects();
    await _saveTasks();
  }

  Future<StudyTask> addTask(String title,
      {String? subjectId, int estimate = 1}) async {
    final task = StudyTask(
      id: _uuid.v4(),
      title: title.trim(),
      subjectId: subjectId,
      estimatedPomodoros: estimate,
      createdAt: DateTime.now(),
    );
    _tasks = [..._tasks, task];
    await _saveTasks();
    return task;
  }

  Future<void> updateTask(StudyTask task) async {
    _tasks = [for (final t in _tasks) t.id == task.id ? task : t];
    await _saveTasks();
  }

  Future<void> deleteTask(String id) async {
    _tasks = _tasks.where((t) => t.id != id).toList();
    await _saveTasks();
  }

  /// Puts a deleted task back where it was (for "Undo").
  Future<void> restoreTask(StudyTask task, int index) async {
    _tasks = [..._tasks]..insert(index.clamp(0, _tasks.length), task);
    await _saveTasks();
  }

  int indexOfTask(String id) => _tasks.indexWhere((t) => t.id == id);

  Future<void> setDone(String id, bool done) async {
    final task = taskById(id);
    if (task != null) await updateTask(task.copyWith(done: done));
  }

  Future<void> clearDone() async {
    _tasks = _tasks.where((t) => !t.done).toList();
    await _saveTasks();
  }

  /// Called when a focus session for this task completes.
  Future<void> recordPomodoro(String taskId) async {
    final task = taskById(taskId);
    if (task == null) return;
    await updateTask(
        task.copyWith(completedPomodoros: task.completedPomodoros + 1));
  }

  Future<void> _saveSubjects() async {
    notifyListeners();
    await _repo.saveSubjects(_subjects);
  }

  Future<void> _saveTasks() async {
    notifyListeners();
    await _repo.saveTasks(_tasks);
  }
}
