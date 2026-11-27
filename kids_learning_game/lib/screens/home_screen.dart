import 'dart:math';

import 'package:flutter/material.dart';

import '../services/strings.dart';
import '../services/tts_service.dart';
import '../widgets/app_theme.dart';
import '../widgets/bouncy_button.dart';
import '../widgets/hold_button.dart';
import '../widgets/mascot.dart';
import '../widgets/stars_badge.dart';
import 'curriculum_screen.dart';
import 'game_registry.dart';
import 'level_select_screen.dart';
import 'settings_screen.dart';

/// Home: deep-blue playroom with the mascot on a glowing stage and
/// big game cards (two rows that scroll sideways in landscape).
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  void _open(BuildContext context, GameInfo g) {
    TtsService.I.speak(tr(g.id));
    final Widget page = g.page != null ? g.page!() : LevelSelectScreen(game: g);
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  void _curriculum(BuildContext context) {
    TtsService.I.speak(tr('curriculum'));
    Navigator.push(context, MaterialPageRoute(builder: (_) => const CurriculumScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1B2B94), Color(0xFF2A1F9E), Color(0xFF3B1D9E)],
          ),
        ),
        child: Stack(children: [
          const Positioned.fill(child: CustomPaint(painter: _BgPainter())),
          SafeArea(
            child: Column(children: [
              _topBar(context),
              Expanded(
                child: LayoutBuilder(builder: (context, c) {
                  final landscape = c.maxWidth > c.maxHeight;
                  return landscape ? _landscape(context, c) : _portrait(context, c);
                }),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _topBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
      child: Row(children: [
        const StarsBadge(),
        const SizedBox(width: 12),
        Expanded(
          child: Center(
            child: Text(tr('appName'),
                overflow: TextOverflow.ellipsis,
                style: kidText(30, color: Colors.white).copyWith(
                  shadows: const [Shadow(color: Color(0x66000000), offset: Offset(0, 3), blurRadius: 6)],
                )),
          ),
        ),
        Column(mainAxisSize: MainAxisSize.min, children: [
          HoldToOpen(
            size: 58,
            onComplete: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
            child: Container(
              width: 50,
              height: 50,
              decoration: const BoxDecoration(
                gradient: LinearGradient(colors: [Color(0xFF7DE3FF), Color(0xFF3AA0FF)]),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.family_restroom_rounded, color: Colors.white, size: 30),
            ),
          ),
          Text(tr('parents'), style: kidText(13, color: Colors.white70)),
        ]),
      ]),
    );
  }

  Widget _landscape(BuildContext context, BoxConstraints c) {
    const gap = 16.0;
    final h = c.maxHeight;
    final cardH = (h - gap * 3) / 2;
    final cardW = cardH * 0.95;
    final cols = <Widget>[];
    for (var i = 0; i < allGames.length; i += 2) {
      cols.add(Padding(
        padding: const EdgeInsets.only(right: gap),
        child: Column(children: [
          _card(context, allGames[i], cardW, cardH),
          const SizedBox(height: gap),
          if (i + 1 < allGames.length) _card(context, allGames[i + 1], cardW, cardH),
        ]),
      ));
    }
    return Row(children: [
      SizedBox(width: min(220, c.maxWidth * 0.2), child: const _MascotStage()),
      Expanded(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(4, gap, gap, gap),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _CurriculumCard(width: cardW * 1.15, height: h - gap * 2, onTap: () => _curriculum(context)),
            const SizedBox(width: gap),
            ...cols,
          ]),
        ),
      ),
    ]);
  }

  Widget _portrait(BuildContext context, BoxConstraints c) {
    const gap = 14.0;
    final cols = c.maxWidth > 600 ? 3 : 2;
    final cardW = (c.maxWidth - gap * (cols + 1)) / cols;
    return ListView(padding: const EdgeInsets.all(gap), children: [
      Row(children: [
        const SizedBox(width: 110, height: 150, child: _MascotStage()),
        const SizedBox(width: 8),
        Expanded(child: _CurriculumCard(width: double.infinity, height: 170, onTap: () => _curriculum(context))),
      ]),
      const SizedBox(height: gap),
      Wrap(spacing: gap, runSpacing: gap, children: [
        for (final g in allGames) _card(context, g, cardW, cardW * 1.05),
      ]),
    ]);
  }

  Widget _card(BuildContext context, GameInfo g, double w, double h) =>
      GameCard(game: g, width: w, height: h, onTap: () => _open(context, g));
}

/// Card with a label tab on top, white frame and a gradient "window".
class GameCard extends StatelessWidget {
  const GameCard({super.key, required this.game, required this.width, required this.height, required this.onTap});
  final GameInfo game;
  final double width, height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const tabH = 34.0;
    return Pressable(
      onTap: onTap,
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(children: [
          Positioned.fill(
            top: tabH - 6,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(38),
                boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 14, offset: Offset(0, 8))],
              ),
              padding: const EdgeInsets.all(6),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(32),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: game.colors),
                  ),
                  child: Stack(children: [
                    // soft bubbles for depth
                    Positioned(right: -20, top: -20, child: _blob(80, Colors.white.withOpacity(0.18))),
                    Positioned(left: -15, bottom: -25, child: _blob(70, Colors.white.withOpacity(0.12))),
                    Center(child: FractionallySizedBox(widthFactor: 0.7, heightFactor: 0.7, child: FittedBox(child: CardArt(game.art)))),
                    if (game.sub.isNotEmpty)
                      Positioned(
                        right: 10,
                        bottom: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                          child: Text(game.sub, style: kidText(20, color: game.color)),
                        ),
                      ),
                    if (game.isNew)
                      Banner(
                        message: 'NEW',
                        location: BannerLocation.topEnd,
                        color: AppColors.red,
                        textStyle: kidText(12, color: Colors.white),
                      ),
                  ]),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: width * 0.14,
            right: width * 0.14,
            height: tabH,
            child: Container(
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
              ),
              child: FittedBox(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(tr(game.id).toUpperCase(), style: kidText(18, color: AppColors.navy)),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _blob(double s, Color c) => Container(width: s, height: s, decoration: BoxDecoration(color: c, shape: BoxShape.circle));
}

class _CurriculumCard extends StatelessWidget {
  const _CurriculumCard({required this.width, required this.height, required this.onTap});
  final double width, height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        width: width,
        height: height,
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(34),
          boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 14, offset: Offset(0, 8))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF1F7A54), Color(0xFF2E8B57), Color(0xFF8B5A2B)],
                stops: [0, 0.62, 0.62],
              ),
            ),
            child: Column(children: [
              Expanded(
                flex: 6,
                child: Center(
                  child: FittedBox(
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Text('ABC  123\n✏️ 🍎 ⭐', textAlign: TextAlign.center, style: kidText(34, color: Colors.white)),
                    ),
                  ),
                ),
              ),
              Expanded(
                flex: 4,
                child: FittedBox(
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('🦁 🐼 🐰 🦒', style: TextStyle(fontSize: 34)),
                      Text(tr('curriculum'), style: kidText(24, color: Colors.white)),
                    ]),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _MascotStage extends StatelessWidget {
  const _MascotStage();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = min(c.maxWidth, c.maxHeight * 0.75);
      return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Mascot(size: w * 0.85),
        Container(
          width: w,
          height: w * 0.22,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.all(Radius.elliptical(w, w * 0.22)),
            gradient: const LinearGradient(colors: [Color(0xFF5FE1FF), Color(0xFF2F80FF)]),
            boxShadow: const [BoxShadow(color: Color(0xAA5FE1FF), blurRadius: 24, spreadRadius: 2)],
          ),
        ),
      ]);
    });
  }
}

/// Faint letters, numbers and stars floating in the background.
class _BgPainter extends CustomPainter {
  const _BgPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = Random(7);
    const items = ['A', 'b', '3', '★', 'C', '7', '●', 'z', '★', '5', 'M', '●'];
    for (var i = 0; i < 26; i++) {
      final tp = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: items[i % items.length],
          style: TextStyle(
            fontFamily: 'Fredoka',
            fontSize: 22 + r.nextDouble() * 40,
            color: Colors.white.withOpacity(0.05 + r.nextDouble() * 0.06),
          ),
        ),
      )..layout();
      tp.paint(canvas, Offset(r.nextDouble() * size.width, r.nextDouble() * size.height));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
