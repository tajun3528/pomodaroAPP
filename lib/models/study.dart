/// A finished (or stopped-early) focus session in your history.
class FocusSession {
  const FocusSession({
    required this.id,
    required this.startedAt,
    required this.endedAt,
    required this.planned,
    required this.focused,
    required this.completed,
    this.subjectId,
    this.taskId,
  });

  final String id;
  final DateTime startedAt;
  final DateTime endedAt;
  final Duration planned;

  /// Time actually spent focusing (pauses excluded).
  final Duration focused;

  /// True if the timer ran to the end; false if it was stopped early.
  final bool completed;
  final String? subjectId;
  final String? taskId;

  Map<String, Object?> toJson() => {
        'id': id,
        'startedAt': startedAt.millisecondsSinceEpoch,
        'endedAt': endedAt.millisecondsSinceEpoch,
        'plannedS': planned.inSeconds,
        'focusedS': focused.inSeconds,
        'completed': completed,
        'subjectId': subjectId,
        'taskId': taskId,
      };

  static FocusSession? fromJson(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final id = raw['id'] as String?;
    final started = (raw['startedAt'] as num?)?.toInt();
    final ended = (raw['endedAt'] as num?)?.toInt();
    if (id == null || started == null || ended == null) return null;
    return FocusSession(
      id: id,
      startedAt: DateTime.fromMillisecondsSinceEpoch(started),
      endedAt: DateTime.fromMillisecondsSinceEpoch(ended),
      planned: Duration(seconds: (raw['plannedS'] as num?)?.toInt() ?? 0),
      focused: Duration(seconds: (raw['focusedS'] as num?)?.toInt() ?? 0),
      completed: raw['completed'] as bool? ?? false,
      subjectId: raw['subjectId'] as String?,
      taskId: raw['taskId'] as String?,
    );
  }
}

/// Something you study, e.g. "Math". [color] is an ARGB value.
class Subject {
  const Subject({required this.id, required this.name, required this.color});

  final String id;
  final String name;
  final int color;

  /// Colors given to new subjects in turn.
  static const palette = <int>[
    0xFFE8533F, // tomato
    0xFF3D7FD9, // blue
    0xFF2E9E6A, // green
    0xFF9C5BD6, // purple
    0xFFE59A1A, // amber
    0xFF1E9FB0, // teal
    0xFFD84C8A, // pink
    0xFF6D7A8C, // slate
  ];

  Subject copyWith({String? name, int? color}) =>
      Subject(id: id, name: name ?? this.name, color: color ?? this.color);

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'color': color};

  static Subject? fromJson(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final id = raw['id'] as String?;
    final name = raw['name'] as String?;
    if (id == null || name == null) return null;
    return Subject(
      id: id,
      name: name,
      color: (raw['color'] as num?)?.toInt() ?? palette.first,
    );
  }
}

/// A to-do item with an estimate in pomodoros.
class StudyTask {
  const StudyTask({
    required this.id,
    required this.title,
    required this.createdAt,
    this.subjectId,
    this.estimatedPomodoros = 1,
    this.completedPomodoros = 0,
    this.done = false,
  });

  final String id;
  final String title;
  final String? subjectId;
  final int estimatedPomodoros;
  final int completedPomodoros;
  final bool done;
  final DateTime createdAt;

  static const Object _unset = Object();

  StudyTask copyWith({
    String? title,
    Object? subjectId = _unset,
    int? estimatedPomodoros,
    int? completedPomodoros,
    bool? done,
  }) {
    return StudyTask(
      id: id,
      title: title ?? this.title,
      subjectId:
          identical(subjectId, _unset) ? this.subjectId : subjectId as String?,
      estimatedPomodoros: estimatedPomodoros ?? this.estimatedPomodoros,
      completedPomodoros: completedPomodoros ?? this.completedPomodoros,
      done: done ?? this.done,
      createdAt: createdAt,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'subjectId': subjectId,
        'estimated': estimatedPomodoros,
        'completed': completedPomodoros,
        'done': done,
        'createdAt': createdAt.millisecondsSinceEpoch,
      };

  static StudyTask? fromJson(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final id = raw['id'] as String?;
    final title = raw['title'] as String?;
    if (id == null || title == null) return null;
    return StudyTask(
      id: id,
      title: title,
      subjectId: raw['subjectId'] as String?,
      estimatedPomodoros: (raw['estimated'] as num?)?.toInt() ?? 1,
      completedPomodoros: (raw['completed'] as num?)?.toInt() ?? 0,
      done: raw['done'] as bool? ?? false,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
          (raw['createdAt'] as num?)?.toInt() ?? 0),
    );
  }
}
