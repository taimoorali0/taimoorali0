import 'dart:async';

import 'package:flutter/material.dart';

import '../services/strings.dart';
import '../services/tts_service.dart';
import '../widgets/app_theme.dart';
import '../widgets/mascot.dart';
import '../services/storage_service.dart';
import 'home_screen.dart';
import 'profile_screens.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    TtsService.I.speak(tr('welcome'));
    _timer = Timer(const Duration(milliseconds: 2600), _go);
  }

  bool _left = false;

  void _go() {
    if (!mounted || _left) return; // tap + timer must not navigate twice
    _left = true;
    _timer?.cancel();
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 500),
      pageBuilder: (_, __, ___) => AppState.I.profiles.isEmpty
          ? const ProfileEditScreen(first: true)
          : (AppState.I.profiles.length > 1 ? const ProfileSelectScreen() : const HomeScreen()),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    ));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: GestureDetector(
        onTap: _go,
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF8EC5FC), Color(0xFFE0C3FC)],
            ),
          ),
          child: Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 900),
              curve: Curves.elasticOut,
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Mascot(size: 180),
                const SizedBox(height: 16),
                Text(tr('appName'), style: kidText(48, color: Colors.white)),
                const SizedBox(height: 8),
                const Text('🍎 ➕ 🔤 🃏 🎨', style: TextStyle(fontSize: 36)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
