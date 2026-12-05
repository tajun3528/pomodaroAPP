import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:study_pomodoro/data/app_repository.dart';
import 'package:study_pomodoro/data/local_store.dart';
import 'package:study_pomodoro/models/study.dart';
import 'package:study_pomodoro/models/timer_settings.dart';

void main() {
  late Directory dir;
  late LocalStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('pomodoro_store_test');
    store = LocalStore(dir);
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('a missing file reads as null', () async {
    expect(await store.read('nothing.json'), isNull);
  });

  test('writes are read back and leave no temp file behind', () async {
    await store.write('a.json', {'x': 1, 'list': [1, 2]});
    expect(await store.read('a.json'), {'x': 1, 'list': [1, 2]});
    expect(File('${dir.path}/a.json.tmp').existsSync(), isFalse);
  });

  test('overlapping writes to one file finish in order', () async {
    final writes = [for (var i = 0; i < 20; i++) store.write('n.json', i)];
    await Future.wait(writes);
    expect(await store.read('n.json'), 19);
  });

  test('a damaged file reads as null and a copy is kept', () async {
    await File('${dir.path}/bad.json').writeAsString('{not json');
    expect(await store.read('bad.json'), isNull);
    expect(File('${dir.path}/bad.json.corrupt').existsSync(), isTrue);
  });

  group('AppRepository', () {
    test('settings default when nothing is saved, and round-trip', () async {
      final repo = AppRepository(store);
      expect(await repo.loadSettings(), const TimerSettings());
      const changed = TimerSettings(focusMinutes: 40, dailyGoal: 6);
      await repo.saveSettings(changed);
      expect(await AppRepository(LocalStore(dir)).loadSettings(), changed);
    });

    test('unreadable list entries are skipped', () async {
      final good = FocusSession(
        id: 'a',
        startedAt: DateTime(2026, 12, 1, 9),
        endedAt: DateTime(2026, 12, 1, 9, 25),
        planned: const Duration(minutes: 25),
        focused: const Duration(minutes: 25),
        completed: true,
      );
      await File('${dir.path}/sessions.json').writeAsString(
          jsonEncode([good.toJson(), 'garbage', {'id': 'no-dates'}]));
      final sessions = await AppRepository(store).loadSessions();
      expect(sessions, hasLength(1));
      expect(sessions.single.id, 'a');
      expect(sessions.single.focused, const Duration(minutes: 25));
    });

    test('subjects and tasks round-trip', () async {
      final repo = AppRepository(store);
      await repo.saveSubjects(
          const [Subject(id: 's', name: 'Math', color: 0xFF3D7FD9)]);
      await repo.saveTasks([
        StudyTask(
          id: 't',
          title: 'Chapter 3',
          subjectId: 's',
          estimatedPomodoros: 3,
          completedPomodoros: 1,
          createdAt: DateTime(2026, 12, 1),
        ),
      ]);
      final subjects = await repo.loadSubjects();
      final tasks = await repo.loadTasks();
      expect(subjects.single.name, 'Math');
      expect(tasks.single.title, 'Chapter 3');
      expect(tasks.single.subjectId, 's');
      expect(tasks.single.completedPomodoros, 1);
    });
  });
}
