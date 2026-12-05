import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../models/timer_settings.dart';

/// Loops background noise during focus.
abstract class NoisePlayer {
  /// Plays [type] (or stops for [NoiseType.off]) at [volume] (0–1).
  Future<void> play(NoiseType type, double volume);
  Future<void> stop();
}

class AudioNoisePlayer implements NoisePlayer {
  AudioPlayer? _player;
  NoiseType _playing = NoiseType.off;

  @override
  Future<void> play(NoiseType type, double volume) async {
    final asset = type.asset;
    if (asset == null) return stop();
    try {
      final player = _player ??= AudioPlayer(playerId: 'focus_noise');
      await player.setVolume(volume);
      if (_playing == type) return;
      await player.setReleaseMode(ReleaseMode.loop);
      await player.play(AssetSource(asset), volume: volume);
      _playing = type;
    } catch (e) {
      debugPrint('Noise playback failed: $e');
    }
  }

  @override
  Future<void> stop() async {
    if (_playing == NoiseType.off) return;
    _playing = NoiseType.off;
    try {
      await _player?.stop();
    } catch (e) {
      debugPrint('Noise stop failed: $e');
    }
  }
}

/// Keeps the screen on (only while focus runs, if the user wants it).
abstract class ScreenAwake {
  Future<void> set(bool on);
}

class WakelockScreenAwake implements ScreenAwake {
  bool? _on;

  @override
  Future<void> set(bool on) async {
    if (_on == on) return;
    _on = on;
    try {
      await WakelockPlus.toggle(enable: on);
    } catch (e) {
      debugPrint('Wakelock failed: $e');
    }
  }
}
