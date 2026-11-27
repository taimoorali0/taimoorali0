import 'package:flutter/material.dart';

import '../games/addition_game.dart';
import '../games/memory_game.dart';
import '../games/multiplication_game.dart';
import '../games/painting/painting_menu.dart';
import '../games/word_game.dart';
import '../services/strings.dart';
import '../services/tts_service.dart';
import '../widgets/app_theme.dart';
import '../widgets/bouncy_button.dart';
import '../widgets/hold_button.dart';
import '../widgets/mascot.dart';
import '../widgets/stars_badge.dart';
import 'level_select_screen.dart';
import 'settings_screen.dart';

class GameInfo {
  const GameInfo(this.id, this.emoji, this.color, this.builder);
  final String id; // also the strings key for its name
  final String emoji;
  final Color color;

  /// Builds the game for a level. Null = no levels (painting).
  final Widget Function(int level)? builder;
}

final List<GameInfo> games = [
  GameInfo('addition', '🍎➕', AppColors.red, (l) => AdditionGame(level: l)),
  GameInfo('multiplication', '🧺✖️', AppColors.orange, (l) => MultiplicationGame(level: l)),
  GameInfo('words', '🐱🔤', AppColors.green, (l) => WordGame(level: l)),
  GameInfo('memory', '🃏🐶', AppColors.blue, (l) => MemoryGame(level: l)),
  const GameInfo('painting', '🎨🖌️', AppColors.purple, null),
];

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  void _open(BuildContext context, GameInfo g) {
    TtsService.I.speak(tr(g.id));
    final Widget page = g.builder == null
        ? const PaintingMenu()
        : LevelSelectScreen(game: g);
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Row(children: [
              const Mascot(size: 72),
              const SizedBox(width: 8),
              Expanded(
                child: Text(tr('appName'),
                    style: kidText(30), overflow: TextOverflow.ellipsis),
              ),
              const StarsBadge(),
              const SizedBox(width: 12),
              HoldToOpen(
                onComplete: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const SettingsScreen())),
                child: Container(
                  width: 60,
                  height: 60,
                  decoration: const BoxDecoration(
                      color: Colors.white, shape: BoxShape.circle),
                  child: const Icon(Icons.settings_rounded,
                      size: 38, color: AppColors.dark),
                ),
              ),
            ]),
          ),
          Expanded(
            child: LayoutBuilder(builder: (context, c) {
              final landscape = c.maxWidth > c.maxHeight;
              final cols = landscape ? (c.maxWidth > 900 ? 5 : 3) : 2;
              final rows = (games.length / cols).ceil();
              const gap = 16.0;
              final w = (c.maxWidth - gap * (cols + 1)) / cols;
              final h = (c.maxHeight - gap * (rows + 1)) / rows;
              final ratio = (w / h).clamp(0.7, 1.6);
              return GridView.count(
                padding: const EdgeInsets.all(gap),
                crossAxisCount: cols,
                mainAxisSpacing: gap,
                crossAxisSpacing: gap,
                childAspectRatio: ratio,
                children: [
                  for (final g in games)
                    BouncyButton(
                      color: g.color,
                      onTap: () => _open(context, g),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Expanded(
                            child: FittedBox(
                              child: Text(g.emoji, style: const TextStyle(fontSize: 80)),
                            ),
                          ),
                          FittedBox(
                            child: Text(tr(g.id), style: kidText(26, color: Colors.white)),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            }),
          ),
        ]),
      ),
    );
  }
}
