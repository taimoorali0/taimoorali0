import 'package:flutter_tts/flutter_tts.dart';

import 'storage_service.dart';

/// Wraps flutter_tts (uses the phone's offline TTS engine).
/// Urdu needs an Urdu voice installed on the phone (Google TTS -> Urdu).
class TtsService {
  TtsService._();
  static final TtsService I = TtsService._();

  final FlutterTts _tts = FlutterTts();
  String? _currentTag;
  int _gen = 0; // newest request wins

  Future<void> init() async {
    try {
      await _tts.setSpeechRate(0.42);
      await _tts.setPitch(1.15);
      await _tts.setVolume(1.0);
      await _tts.awaitSpeakCompletion(true);
    } catch (_) {}
  }

  Future<void> _setLang(String code) async {
    final tag = code == 'ur' ? 'ur-PK' : 'en-US';
    if (_currentTag == tag) return;
    _currentTag = tag;
    try {
      await _tts.setLanguage(tag);
    } catch (_) {}
  }

  /// Speak text. [lang] overrides the app language (e.g. English words).
  Future<void> speak(String text, {String? lang}) =>
      speakAll([(text, lang)]);

  /// Speak several parts in order, each in its own language.
  Future<void> speakAll(List<(String, String?)> parts) async {
    if (!AppState.I.voice) return;
    final g = ++_gen;
    try {
      await _tts.stop();
      for (final p in parts) {
        if (g != _gen) return;
        await _setLang(p.$2 ?? AppState.I.lang);
        if (g != _gen) return;
        await _tts.speak(p.$1);
      }
    } catch (_) {}
  }

  Future<void> stop() async {
    _gen++;
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
