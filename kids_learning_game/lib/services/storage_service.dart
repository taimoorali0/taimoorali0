import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Number of correct answers needed to unlock the next level.
const int kCorrectToUnlock = 5;

/// Global app state: settings, stars and level progress.
/// Everything is persisted locally with shared_preferences.
class AppState extends ChangeNotifier {
  AppState._();
  static final AppState I = AppState._();

  late SharedPreferences _p;

  String lang = 'en'; // 'en' or 'ur'
  bool sound = true; // sound effects
  bool voice = true; // spoken instructions
  int stars = 0;

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    lang = _p.getString('lang') ?? 'en';
    sound = _p.getBool('sound') ?? true;
    voice = _p.getBool('voice') ?? true;
    stars = _p.getInt('stars') ?? 0;
  }

  bool get isUrdu => lang == 'ur';

  Future<void> setLang(String v) async {
    lang = v;
    await _p.setString('lang', v);
    notifyListeners();
  }

  Future<void> setSound(bool v) async {
    sound = v;
    await _p.setBool('sound', v);
    notifyListeners();
  }

  Future<void> setVoice(bool v) async {
    voice = v;
    await _p.setBool('voice', v);
    notifyListeners();
  }

  /// Highest unlocked level (1..3) for a game.
  int unlocked(String game) => _p.getInt('${game}_unlocked') ?? 1;

  /// Correct answers so far on a level.
  int correct(String game, int level) => _p.getInt('${game}_c$level') ?? 0;

  /// Records a correct answer. Returns true if a NEW level was just unlocked.
  Future<bool> addCorrect(String game, int level) async {
    stars++;
    await _p.setInt('stars', stars);
    final c = correct(game, level) + 1;
    await _p.setInt('${game}_c$level', c);
    var newlyUnlocked = false;
    if (c >= kCorrectToUnlock && level < 3 && unlocked(game) <= level) {
      await _p.setInt('${game}_unlocked', level + 1);
      newlyUnlocked = true;
    }
    notifyListeners();
    return newlyUnlocked;
  }

  int getInt(String key, [int def = 0]) => _p.getInt(key) ?? def;
  Future<void> setInt(String key, int v) async {
    await _p.setInt(key, v);
    notifyListeners();
  }

  Future<void> resetProgress() async {
    for (final k in _p.getKeys().toList()) {
      if (k != 'lang' && k != 'sound' && k != 'voice') await _p.remove(k);
    }
    stars = 0;
    notifyListeners();
  }
}
