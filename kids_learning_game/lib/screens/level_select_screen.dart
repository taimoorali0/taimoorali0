import 'package:flutter/material.dart';

import '../services/storage_service.dart';
import '../services/strings.dart';
import '../services/tts_service.dart';
import '../widgets/app_theme.dart';
import '../widgets/bouncy_button.dart';
import '../widgets/game_scaffold.dart';
import 'home_screen.dart';

class LevelSelectScreen extends StatelessWidget {
  const LevelSelectScreen({super.key, required this.game});
  final GameInfo game;

  static const _names = ['easy', 'medium', 'hard'];
  static const _colors = [AppColors.green, AppColors.orange, AppColors.red];

  void _tap(BuildContext context, int level) {
    if (level > AppState.I.unlocked(game.id)) {
      TtsService.I.speak(tr('locked'));
      return;
    }
    TtsService.I.speak(tr(_names[level - 1]));
    Navigator.push(context, MaterialPageRoute(builder: (_) => game.builder!(level)));
  }

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      emoji: game.emoji,
      title: tr(game.id),
      color: game.color,
      onRepeat: () => TtsService.I.speak(tr('chooseLevel')),
      body: ListenableBuilder(
        listenable: AppState.I,
        builder: (context, _) {
          final unlocked = AppState.I.unlocked(game.id);
          return LayoutBuilder(builder: (context, c) {
            final landscape = c.maxWidth > c.maxHeight;
            final cards = [
              for (var l = 1; l <= 3; l++)
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: _LevelCard(
                    level: l,
                    label: tr(_names[l - 1]),
                    color: l <= unlocked ? _colors[l - 1] : Colors.grey,
                    locked: l > unlocked,
                    progress: AppState.I.correct(game.id, l).clamp(0, kCorrectToUnlock),
                    onTap: () => _tap(context, l),
                  ),
                ),
            ];
            return Center(
              child: SingleChildScrollView(
                scrollDirection: landscape ? Axis.horizontal : Axis.vertical,
                child: landscape
                    ? Row(children: cards)
                    : Column(children: cards),
              ),
            );
          });
        },
      ),
    );
  }
}

class _LevelCard extends StatelessWidget {
  const _LevelCard({
    required this.level,
    required this.label,
    required this.color,
    required this.locked,
    required this.progress,
    required this.onTap,
  });

  final int level;
  final String label;
  final Color color;
  final bool locked;
  final int progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return BouncyButton(
      width: 230,
      height: 170,
      color: color,
      onTap: onTap,
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(locked ? '🔒' : '⭐' * level, style: const TextStyle(fontSize: 46)),
        Text(label, style: kidText(28, color: Colors.white)),
        const SizedBox(height: 6),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < kCorrectToUnlock; i++)
            Container(
              margin: const EdgeInsets.all(3),
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < progress ? AppColors.yellow : Colors.white54,
              ),
            ),
        ]),
      ]),
    );
  }
}
