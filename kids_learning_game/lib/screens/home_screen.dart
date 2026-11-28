import 'dart:math';

import 'package:flutter/material.dart';

import '../services/storage_service.dart';
import '../services/strings.dart';
import '../services/tts_service.dart';
import '../widgets/app_theme.dart';
import '../widgets/bouncy_button.dart';
import '../widgets/hold_button.dart';
import '../widgets/mascot.dart';
import '../widgets/sky_background.dart';
import '../widgets/stars_badge.dart';
import 'curriculum_screen.dart';
import 'game_registry.dart';
import 'level_select_screen.dart';
import 'profile_screens.dart';
import 'settings_screen.dart';

/// Home: bright sky playground. Shows the games that fit the child's age,
/// with a button to see all games.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool showAll = false;

  void _open(GameInfo g) {
    TtsService.I.speak(tr(g.id));
    final Widget page = g.page != null ? g.page!() : LevelSelectScreen(game: g);
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  void _curriculum() {
    TtsService.I.speak(tr('curriculum'));
    Navigator.push(context, MaterialPageRoute(builder: (_) => const CurriculumScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SkyBackground(
        child: SafeArea(
          child: ListenableBuilder(
            listenable: AppState.I,
            builder: (context, _) {
              final age = AppState.I.age;
              final games = showAll ? allGames : allGames.where((g) => g.fitsAge(age)).toList();
              return Column(children: [
                _topBar(),
                Expanded(
                  child: LayoutBuilder(builder: (context, c) {
                    final landscape = c.maxWidth > c.maxHeight;
                    return landscape ? _landscape(c, games) : _portrait(c, games);
                  }),
                ),
              ]);
            },
          ),
        ),
      ),
    );
  }

  Widget _topBar() {
    final p = AppState.I.current;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(children: [
        // Player chip: tap to switch child
        Pressable(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileSelectScreen())),
          child: Container(
            padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(40),
              boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 8, offset: Offset(0, 4))],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: Color(0xFFFFF0B3), shape: BoxShape.circle),
                child: Text(p?.avatar ?? '🙂', style: const TextStyle(fontSize: 34)),
              ),
              if (MediaQuery.of(context).size.width >= 560) ...[
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 140),
                  child: Text(p?.name ?? '', overflow: TextOverflow.ellipsis, style: kidText(22)),
                ),
              ] else
                const SizedBox(width: 4),
            ]),
          ),
        ),
        const SizedBox(width: 10),
        const StarsBadge(),
        const Spacer(),
        Flexible(
          flex: 0,
          child: Pressable(
          onTap: () => setState(() => showAll = !showAll),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: showAll ? AppColors.purple : Colors.white,
              borderRadius: BorderRadius.circular(30),
            ),
            child: Text(showAll ? '🌍' : '🎂 ${AppState.I.age}',
                style: kidText(20, color: showAll ? Colors.white : AppColors.purple)),
          ),
        ),
        ),
        const SizedBox(width: 10),
        HoldToOpen(
          size: 60,
          onComplete: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
          child: Container(
            width: 52,
            height: 52,
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
            child: const Icon(Icons.settings_rounded, color: AppColors.dark, size: 32),
          ),
        ),
      ]),
    );
  }

  Widget _landscape(BoxConstraints c, List<GameInfo> games) {
    const gap = 16.0;
    final h = c.maxHeight;
    final cardH = (h - gap * 3) / 2;
    final cardW = cardH * 0.92;
    final cols = <Widget>[];
    for (var i = 0; i < games.length; i += 2) {
      cols.add(Padding(
        padding: const EdgeInsets.only(right: gap),
        child: Column(children: [
          GameCard(game: games[i], width: cardW, height: cardH, onTap: () => _open(games[i]), index: i),
          const SizedBox(height: gap),
          if (i + 1 < games.length)
            GameCard(game: games[i + 1], width: cardW, height: cardH, onTap: () => _open(games[i + 1]), index: i + 1),
        ]),
      ));
    }
    return Row(children: [
      SizedBox(width: min(200, c.maxWidth * 0.2), child: const _MascotHello()),
      Expanded(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(4, gap, gap, gap),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _PathCard(width: cardW * 1.1, height: h - gap * 2, onTap: _curriculum),
            const SizedBox(width: gap),
            ...cols,
          ]),
        ),
      ),
    ]);
  }

  Widget _portrait(BoxConstraints c, List<GameInfo> games) {
    const gap = 14.0;
    final cols = c.maxWidth > 600 ? 3 : 2;
    final cardW = (c.maxWidth - gap * (cols + 1)) / cols;
    return ListView(padding: const EdgeInsets.all(gap), children: [
      Row(children: [
        const SizedBox(width: 110, height: 160, child: _MascotHello()),
        const SizedBox(width: 8),
        Expanded(child: _PathCard(width: double.infinity, height: 170, onTap: _curriculum)),
      ]),
      const SizedBox(height: gap),
      Wrap(spacing: gap, runSpacing: gap, children: [
        for (var i = 0; i < games.length; i++)
          GameCard(game: games[i], width: cardW, height: cardW * 1.08, onTap: () => _open(games[i]), index: i),
      ]),
    ]);
  }
}

/// Playful game card: bright gradient "cushion", big picture, name below.
/// Cards gently bob up and down so the screen feels alive.
class GameCard extends StatefulWidget {
  const GameCard({super.key, required this.game, required this.width, required this.height, required this.onTap, this.index = 0});
  final GameInfo game;
  final double width, height;
  final VoidCallback onTap;
  final int index;

  @override
  State<GameCard> createState() => _GameCardState();
}

class _GameCardState extends State<GameCard> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: Duration(milliseconds: 1800 + (widget.index % 4) * 250))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.game;
    return Pressable(
      onTap: widget.onTap,
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(40),
            boxShadow: [
              BoxShadow(color: g.color.withOpacity(0.45), blurRadius: 16, offset: const Offset(0, 8)),
            ],
          ),
          padding: const EdgeInsets.all(7),
          child: Column(children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(33),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: g.colors),
                  ),
                  child: Stack(children: [
                    Positioned(right: -18, top: -18, child: _blob(70, Colors.white.withOpacity(0.25))),
                    Positioned(left: -12, bottom: -20, child: _blob(60, Colors.white.withOpacity(0.18))),
                    Center(
                      child: AnimatedBuilder(
                        animation: _c,
                        builder: (_, child) => Transform.translate(
                          offset: Offset(0, -6 * Curves.easeInOut.transform(_c.value)),
                          child: child,
                        ),
                        child: FractionallySizedBox(
                          widthFactor: 0.68,
                          heightFactor: 0.72,
                          child: FittedBox(child: CardArt(g.art)),
                        ),
                      ),
                    ),
                    if (g.sub.isNotEmpty)
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                          child: Text(g.sub, style: kidText(18, color: g.color)),
                        ),
                      ),
                    if (g.isNew)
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
            SizedBox(
              height: 40,
              child: Center(
                child: FittedBox(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(tr(g.id), style: kidText(24, color: AppColors.darker(g.color, 0.2))),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _blob(double s, Color c) => Container(width: s, height: s, decoration: BoxDecoration(color: c, shape: BoxShape.circle));
}

/// Learning Path card (guided route through the games).
class _PathCard extends StatelessWidget {
  const _PathCard({required this.width, required this.height, required this.onTap});
  final double width, height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final step = AppState.I.getInt('curr_step');
    return Pressable(
      onTap: onTap,
      child: Container(
        width: width,
        height: height,
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(40),
          boxShadow: const [BoxShadow(color: Color(0x5532A852), blurRadius: 16, offset: Offset(0, 8))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(33),
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF7BE495), Color(0xFF2FB36D)],
              ),
            ),
            padding: const EdgeInsets.all(10),
            child: FittedBox(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('🗺️', style: TextStyle(fontSize: 70)),
                Text(tr('curriculum'), style: kidText(28, color: Colors.white)),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                  child: Text('🚩 ${step + 1}', style: kidText(22, color: AppColors.green)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _MascotHello extends StatelessWidget {
  const _MascotHello();

  @override
  Widget build(BuildContext context) {
    final name = AppState.I.current?.name ?? '';
    return LayoutBuilder(builder: (context, c) {
      final w = min(c.maxWidth, c.maxHeight * 0.7);
      return GestureDetector(
        onTap: () => TtsService.I.speak(tr('hi', {'n': name})),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
            child: Text('👋', style: TextStyle(fontSize: w * 0.18)),
          ),
          Mascot(size: w * 0.85),
        ]),
      );
    });
  }
}
