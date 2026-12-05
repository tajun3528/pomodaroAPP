import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Small JSON documents in the app's private folder.
///
/// Writes go to `name.tmp` first and are then renamed over the real file, so
/// a crash mid-write never leaves a half-written file. Writes to the same file
/// happen in the order they were requested.
class LocalStore {
  LocalStore(this.directory);

  final Directory directory;
  final Map<String, Future<void>> _queue = {};

  static Future<LocalStore> open() async =>
      LocalStore(await getApplicationSupportDirectory());

  File _file(String name) =>
      File('${directory.path}${Platform.pathSeparator}$name');

  Future<Object?> read(String name) async {
    final file = _file(name);
    if (!await file.exists()) return null;
    try {
      return jsonDecode(await file.readAsString());
    } on FormatException catch (e) {
      // Keep the damaged file for inspection and start fresh.
      debugPrint('LocalStore: $name is not valid JSON ($e)');
      await file.copy('${file.path}.corrupt');
      return null;
    }
  }

  Future<void> write(String name, Object? value) {
    final text = jsonEncode(value);
    final previous = _queue[name] ?? Future<void>.value();
    final next = previous
        .catchError((Object _) {})
        .then((_) => _writeNow(name, text));
    _queue[name] = next;
    return next;
  }

  Future<void> _writeNow(String name, String text) async {
    await directory.create(recursive: true);
    final tmp = _file('$name.tmp');
    await tmp.writeAsString(text, flush: true);
    await tmp.rename(_file(name).path);
  }
}
