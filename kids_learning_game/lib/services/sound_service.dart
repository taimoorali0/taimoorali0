import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

import 'storage_service.dart';

/// Plays short sound effects from assets/sounds/.
///
/// ASSET SWAP: drop real files named `cheer.mp3` and `pop.mp3` into
/// assets/sounds/. Until then the app uses the system click sound, so it
/// runs immediately without any audio files.
class SoundService {
  SoundService._();
  static final SoundService I = SoundService._();

  final AudioPlayer _player = AudioPlayer();
  final Map<String, bool> _exists = {};

  Future<bool> _has(String file) async {
    if (_exists.containsKey(file)) return _exists[file]!;
    try {
      await rootBundle.load('assets/sounds/$file');
      _exists[file] = true;
    } catch (_) {
      _exists[file] = false;
    }
    return _exists[file]!;
  }

  Future<void> _play(String file) async {
    if (!AppState.I.sound) return;
    if (await _has(file)) {
      try {
        await _player.stop();
        await _player.play(AssetSource('sounds/$file'));
        return;
      } catch (_) {}
    }
    SystemSound.play(SystemSoundType.click);
  }

  /// Happy cheer for a correct answer.
  Future<void> cheer() => _play('cheer.mp3');

  /// Soft pop for taps / card flips.
  Future<void> pop() => _play('pop.mp3');

  // Note: there is intentionally NO "wrong answer" sound.
}
