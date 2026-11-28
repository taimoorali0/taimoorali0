import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Levels per game.
const int kLevels = 9;

/// A child profile, stored only on this phone (no internet, no sign-up).
class Profile {
  Profile({required this.id, required this.name, required this.avatar, required this.age});
  final String id;
  String name;
  String avatar; // emoji
  int age; // 1..7

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'avatar': avatar, 'age': age};
  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        id: j['id'] as String,
        name: j['name'] as String,
        avatar: j['avatar'] as String,
        age: (j['age'] as num).toInt(),
      );
}

/// Global app state: settings, child profiles, stars and level progress.
/// Progress is saved per profile with shared_preferences.
class AppState extends ChangeNotifier {
  AppState._();
  static final AppState I = AppState._();

  late SharedPreferences _p;

  String lang = 'en'; // 'en' or 'ur'
  bool sound = true;
  bool voice = true;
  List<Profile> profiles = [];
  String? currentId;

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    lang = _p.getString('lang') ?? 'en';
    sound = _p.getBool('sound') ?? true;
    voice = _p.getBool('voice') ?? true;
    try {
      final raw = _p.getString('profiles');
      if (raw != null) {
        profiles = [
          for (final m in jsonDecode(raw) as List) Profile.fromJson(Map<String, dynamic>.from(m as Map))
        ];
      }
    } catch (_) {
      profiles = [];
    }
    currentId = _p.getString('current');
    if (current == null) currentId = profiles.isEmpty ? null : profiles.first.id;
  }

  bool get isUrdu => lang == 'ur';

  Profile? get current {
    for (final p in profiles) {
      if (p.id == currentId) return p;
    }
    return null;
  }

  int get age => current?.age ?? 5;

  String _k(String k) => 'p${currentId ?? 'guest'}_$k';

  // ---------- profiles ----------
  Future<void> _saveProfiles() async {
    await _p.setString('profiles', jsonEncode([for (final p in profiles) p.toJson()]));
  }

  Future<Profile> addProfile(String name, String avatar, int age) async {
    final p = Profile(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name.trim().isEmpty ? 'Friend' : name.trim(),
      avatar: avatar,
      age: age.clamp(1, 7),
    );
    profiles.add(p);
    await _saveProfiles();
    await selectProfile(p.id);
    return p;
  }

  Future<void> updateProfile(Profile p, {String? name, String? avatar, int? age}) async {
    if (name != null && name.trim().isNotEmpty) p.name = name.trim();
    if (avatar != null) p.avatar = avatar;
    if (age != null) p.age = age.clamp(1, 7);
    await _saveProfiles();
    notifyListeners();
  }

  Future<void> selectProfile(String id) async {
    currentId = id;
    await _p.setString('current', id);
    notifyListeners();
  }

  Future<void> deleteProfile(String id) async {
    for (final k in _p.getKeys().toList()) {
      if (k.startsWith('p${id}_')) await _p.remove(k);
    }
    profiles.removeWhere((p) => p.id == id);
    await _saveProfiles();
    if (currentId == id) {
      currentId = profiles.isEmpty ? null : profiles.first.id;
      if (currentId == null) {
        await _p.remove('current');
      } else {
        await _p.setString('current', currentId!);
      }
    }
    notifyListeners();
  }

  // ---------- settings ----------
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

  // ---------- progress (per profile) ----------
  int get stars => _p.getInt(_k('stars')) ?? 0;

  Future<void> addStar() async {
    await _p.setInt(_k('stars'), stars + 1);
    notifyListeners();
  }

  /// Highest unlocked level (1..kLevels) for a game.
  int unlocked(String game) => _p.getInt(_k('${game}_unlocked')) ?? 1;

  /// Best stars (0..3) earned on a level.
  int levelStars(String game, int level) => _p.getInt(_k('${game}_s$level')) ?? 0;

  /// Saves a won level. Returns true if a NEW level was unlocked.
  Future<bool> completeLevel(String game, int level, int stars) async {
    if (stars > levelStars(game, level)) await _p.setInt(_k('${game}_s$level'), stars);
    var unlockedNew = false;
    if (level < kLevels && unlocked(game) <= level) {
      await _p.setInt(_k('${game}_unlocked'), level + 1);
      unlockedNew = true;
    }
    notifyListeners();
    return unlockedNew;
  }

  int getInt(String key, [int def = 0]) => _p.getInt(_k(key)) ?? def;
  Future<void> setInt(String key, int v) async {
    await _p.setInt(_k(key), v);
    notifyListeners();
  }

  /// Clears stars and levels of the current child.
  Future<void> resetProgress() async {
    final prefix = 'p${currentId ?? 'guest'}_';
    for (final k in _p.getKeys().toList()) {
      if (k.startsWith(prefix)) await _p.remove(k);
    }
    notifyListeners();
  }
}
