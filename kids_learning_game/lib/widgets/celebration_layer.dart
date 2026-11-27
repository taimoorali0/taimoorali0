import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';

import '../services/sound_service.dart';
import '../services/storage_service.dart';
import '../services/strings.dart';
import '../services/tts_service.dart';
import 'app_theme.dart';
import 'bouncy_button.dart';
import 'mascot.dart';

/// Wraps a game screen and can show confetti + a big popping star.
class CelebrationLayer extends StatefulWidget {
  const CelebrationLayer({super.key, required this.child});
  final Widget child;

  @override
  State<CelebrationLayer> createState() => CelebrationLayerState();
}

class CelebrationLayerState extends State<CelebrationLayer>
    with SingleTickerProviderStateMixin {
  final _confetti = ConfettiController(duration: const Duration(milliseconds: 800));
  late final AnimationController _star = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1200));

  void celebrate() {
    _confetti.play();
    _star.forward(from: 0);
  }

  @override
  void dispose() {
    _confetti.dispose();
    _star.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      Positioned.fill(child: widget.child),
      Align(
        alignment: Alignment.topCenter,
        child: ConfettiWidget(
          confettiController: _confetti,
          blastDirectionality: BlastDirectionality.explosive,
          numberOfParticles: 30,
          emissionFrequency: 0.08,
          gravity: 0.25,
          colors: AppColors.bubbles,
        ),
      ),
      IgnorePointer(
        child: Center(
          child: AnimatedBuilder(
            animation: _star,
            builder: (_, __) {
              final t = _star.value;
              if (t == 0 || t == 1) return const SizedBox.shrink();
              final scale = Curves.elasticOut.transform((t * 2).clamp(0.0, 1.0));
              final opacity = t < 0.7 ? 1.0 : (1 - (t - 0.7) / 0.3);
              return Opacity(
                opacity: opacity.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: scale,
                  child: const Text('⭐', style: TextStyle(fontSize: 150)),
                ),
              );
            },
          ),
        ),
      ),
    ]);
  }
}

/// Call on every correct answer: confetti, star, cheer, praise, progress.
Future<void> rewardCorrect(
  BuildContext context,
  GlobalKey<CelebrationLayerState> layer,
  String game,
  int level, {
  bool speakPraise = true,
}) async {
  layer.currentState?.celebrate();
  SoundService.I.cheer();
  if (speakPraise) TtsService.I.speak(praise());
  final unlockedNew = await AppState.I.addCorrect(game, level);
  if (unlockedNew && context.mounted) {
    await Future.delayed(const Duration(milliseconds: 900));
    if (!context.mounted) return;
    TtsService.I.speak(tr('newLevel'));
    await showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppColors.bg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Mascot(size: 110),
            const Text('🔓 ⭐⭐⭐', style: TextStyle(fontSize: 44)),
            const SizedBox(height: 16),
            BouncyButton(
              color: AppColors.green,
              onTap: () => Navigator.pop(ctx),
              child: const Icon(Icons.check_rounded, size: 56, color: Colors.white),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Gentle wrong-answer feedback. No penalty sound.
void gentleTryAgain() => TtsService.I.speak(tr('tryAgain'));
