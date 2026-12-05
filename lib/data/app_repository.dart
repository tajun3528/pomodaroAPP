import '../models/study.dart';
import '../models/timer_settings.dart';
import '../models/timer_state.dart';
import 'local_store.dart';

/// Loads and saves everything the app keeps between launches.
class AppRepository {
  AppRepository(this.store);

  final LocalStore store;

  static const _settingsFile = 'settings.json';
  static const _timerFile = 'timer_state.json';
  static const _subjectsFile = 'subjects.json';
  static const _tasksFile = 'tasks.json';
  static const _sessionsFile = 'sessions.json';

  Future<TimerSettings> loadSettings() async {
    final json = await store.read(_settingsFile);
    return json is Map<String, Object?>
        ? TimerSettings.fromJson(json)
        : const TimerSettings();
  }

  Future<void> saveSettings(TimerSettings settings) =>
      store.write(_settingsFile, settings.toJson());

  Future<TimerState?> loadTimerState() async {
    final json = await store.read(_timerFile);
    return json is Map<String, Object?> ? TimerState.fromJson(json) : null;
  }

  Future<void> saveTimerState(TimerState state) =>
      store.write(_timerFile, state.toJson());

  Future<List<Subject>> loadSubjects() async =>
      _list(await store.read(_subjectsFile), Subject.fromJson);

  Future<void> saveSubjects(List<Subject> subjects) =>
      store.write(_subjectsFile, [for (final s in subjects) s.toJson()]);

  Future<List<StudyTask>> loadTasks() async =>
      _list(await store.read(_tasksFile), StudyTask.fromJson);

  Future<void> saveTasks(List<StudyTask> tasks) =>
      store.write(_tasksFile, [for (final t in tasks) t.toJson()]);

  Future<List<FocusSession>> loadSessions() async =>
      _list(await store.read(_sessionsFile), FocusSession.fromJson);

  Future<void> saveSessions(List<FocusSession> sessions) =>
      store.write(_sessionsFile, [for (final s in sessions) s.toJson()]);

  /// Parses a JSON list, skipping entries that can't be read.
  static List<T> _list<T>(Object? json, T? Function(Object?) parse) => [
        if (json is List)
          for (final item in json)
            if (parse(item) case final T value) value,
      ];
}
