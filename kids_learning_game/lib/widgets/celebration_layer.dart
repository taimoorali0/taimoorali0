import 'dart:math';

import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';

import '../screens/game_registry.dart';
import '../services/sound_service.dart';
import '../services/storage_service.dart';
import '../services/strings.dart';
import '../services/tts_service.dart';
import 'app_theme.dart';
import 'bouncy_button.dart';
import 'mascot.dart';

/// Wraps a game level and runs its rules:
///  * a progress bar: answer [goal] questions right to WIN the level,
///  * hearts: every wrong answer costs a heart, no hearts = LOSE,
///  * win = 1-3 stars (by hearts left), next level unlocks,
///  * confetti + star pop on every correct answer.
class CelebrationLayer extends StatefulWidget {
  const CelebrationLayer({
    super.key,
    required this.child,
    required this.game,
    required this.level,
    this.goal,
    this.hearts,
  });

  final Widget child;
  final String game;
  final int level;
  final int? goal; // default grows with level
  final int? hearts; // default 3 (5 for ages 1-3)

  @override
  State<CelebrationLayer> createState() => CelebrationLayerState();
}

enum RoundResult { playing, won, lost }

class CelebrationLayerState extends State<CelebrationLayer> with TickerProviderStateMixin {
  final _confetti = ConfettiController(duration: const Duration(milliseconds: 800));
  final _bigConfetti = ConfettiController(duration: const Duration(seconds: 2));
  late final AnimationController _star =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  late final AnimationController _heartShake =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 500));

  late int goal = widget.goal ?? (4 + (widget.level + 1) ~/ 2);
  late int maxHearts = widget.hearts ?? (AppState.I.age <= 3 ? 5 : 3);
  late int hearts = maxHearts;
  int done = 0;
  RoundResult result = RoundResult.playing;
  int earnedStars = 0;
  bool unlockedNew = false;
  bool showResult = false;

  bool get isOver => result != RoundResult.playing;

  /// Games whose round is a whole board (memory, match) set their own goal.
  void setRules({int? goal, int? hearts}) {
    setState(() {
      if (goal != null) this.goal = goal;
      if (hearts != null) {
        maxHearts = hearts;
        this.hearts = hearts;
      }
    });
  }

  void celebrate() {
    _confetti.play();
    _star.forward(from: 0);
  }

  /// Returns true while the round continues.
  Future<bool> correct({bool speakPraise = true}) async {
    if (isOver) return false;
    celebrate();
    SoundService.I.cheer();
    AppState.I.addStar();
    setState(() => done++);
    if (done >= goal) {
      await _win();
      return false;
    }
    if (speakPraise) TtsService.I.speak(praise());
    return true;
  }

  void wrong() {
    if (isOver) return;
    setState(() => hearts--);
    _heartShake.forward(from: 0);
    if (hearts <= 0) {
      _lose();
    } else {
      TtsService.I.speak(tr('tryAgain'));
    }
  }

  Future<void> _win() async {
    result = RoundResult.won;
    earnedStars = hearts >= maxHearts ? 3 : (hearts * 2 >= maxHearts ? 2 : 1);
    unlockedNew = await AppState.I.completeLevel(widget.game, widget.level, earnedStars);
    await Future.delayed(const Duration(milliseconds: 700));
    if (!mounted) return;
    _bigConfetti.play();
    setState(() => showResult = true);
    TtsService.I.speak(tr('youWin'));
  }

  Future<void> _lose() async {
    result = RoundResult.lost;
    await Future.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    setState(() => showResult = true);
    TtsService.I.speak(tr('youLose'));
  }

  void _go(int level) {
    TtsService.I.stop();
    final g = gameById(widget.game);
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      pageBuilder: (_, __, ___) => g.builder!(level),
      transitionsBuilder: (_, a, __, c) => FadeTransition(opacity: a, child: c),
    ));
  }

  @override
  void dispose() {
    _confetti.dispose();
    _bigConfetti.dispose();
    _star.dispose();
    _heartShake.dispose();
    super.dispose();
  }

  Widget _hud() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Row(children: [
        Flexible(
          flex: 0,
          child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 150),
          child: FittedBox(
          child: AnimatedBuilder(
          animation: _heartShake,
          builder: (_, child) => Transform.translate(
            offset: Offset(sin(_heartShake.value * pi * 6) * 6 * (1 - _heartShake.value), 0),
            child: child,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < maxHearts; i++)
              AnimatedScale(
                scale: i < hearts ? 1 : 0.75,
                duration: const Duration(milliseconds: 250),
                child: Text(i < hearts ? '❤️' : '🤍', style: const TextStyle(fontSize: 26)),
              ),
          ]),
        ),
        ),
        ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Container(
            height: 26,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 4, offset: Offset(0, 2))],
            ),
            child: LayoutBuilder(builder: (context, c) {
              final f = (done / goal).clamp(0.0, 1.0);
              return Stack(children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 400),
                  curve: Curves.easeOutBack,
                  width: max(0, c.maxWidth * f),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFFFFD23F), Color(0xFFFF9F1C)]),
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                Center(child: Text('⭐ $done / $goal', style: kidText(15, color: AppColors.dark))),
              ]);
            }),
          ),
        ),
        const SizedBox(width: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          decoration: BoxDecoration(color: AppColors.purple, borderRadius: BorderRadius.circular(14)),
          child: Text('${tr('level')} ${widget.level}', style: kidText(16, color: Colors.white)),
        ),
      ]),
    );
  }

  Widget _resultCard() {
    final won = result == RoundResult.won;
    return Positioned.fill(
      child: Container(
        color: Colors.black45,
        alignment: Alignment.center,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.4, end: 1),
          duration: const Duration(milliseconds: 600),
          curve: Curves.elasticOut,
          builder: (_, v, child) => Transform.scale(scale: v, child: child),
          child: Container(
            margin: const EdgeInsets.all(20),
            padding: const EdgeInsets.fromLTRB(28, 20, 28, 24),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: won
                    ? const [Color(0xFFFFF7D6), Color(0xFFFFE2A8)]
                    : const [Color(0xFFE8F1FF), Color(0xFFD6E4FF)],
              ),
              borderRadius: BorderRadius.circular(40),
              border: Border.all(color: Colors.white, width: 6),
              boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 20, offset: Offset(0, 10))],
            ),
            child: FittedBox(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Mascot(size: 100),
                Text(won ? tr('youWinShort') : tr('youLoseShort'),
                    style: kidText(38, color: won ? AppColors.orange : AppColors.blue)),
                const SizedBox(height: 6),
                if (won)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    for (var i = 0; i < 3; i++)
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: 1),
                        duration: Duration(milliseconds: 500 + i * 250),
                        curve: Curves.elasticOut,
                        builder: (_, v, child) => Transform.scale(scale: v, child: child),
                        child: Text(i < earnedStars ? '⭐' : '☆',
                            style: TextStyle(fontSize: 54, color: Colors.grey.shade400)),
                      ),
                  ])
                else
                  const Text('💔', style: TextStyle(fontSize: 54)),
                if (won && unlockedNew) Text('🔓 ${tr('newLevel')}', style: kidText(20, color: AppColors.green)),
                const SizedBox(height: 14),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  BouncyButton(
                    color: AppColors.blue,
                    onTap: () {
                      TtsService.I.stop();
                      Navigator.of(context).pop();
                    },
                    child: const Icon(Icons.grid_view_rounded, size: 44, color: Colors.white),
                  ),
                  const SizedBox(width: 14),
                  BouncyButton(
                    color: AppColors.orange,
                    onTap: () => _go(widget.level),
                    child: const Icon(Icons.replay_rounded, size: 48, color: Colors.white),
                  ),
                  if (won && widget.level < kLevels) ...[
                    const SizedBox(width: 14),
                    BouncyButton(
                      color: AppColors.green,
                      onTap: () => _go(widget.level + 1),
                      child: const Icon(Icons.play_arrow_rounded, size: 54, color: Colors.white),
                    ),
                  ],
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      Positioned.fill(
        child: Column(children: [
          _hud(),
          Expanded(child: AbsorbPointer(absorbing: isOver, child: widget.child)),
        ]),
      ),
      Align(
        alignment: Alignment.topCenter,
        child: ConfettiWidget(
          confettiController: _confetti,
          blastDirectionality: BlastDirectionality.explosive,
          numberOfParticles: 25,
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
                child: Transform.scale(scale: scale, child: const Text('⭐', style: TextStyle(fontSize: 140))),
              );
            },
          ),
        ),
      ),
      if (showResult) _resultCard(),
      Align(
        alignment: Alignment.topCenter,
        child: ConfettiWidget(
          confettiController: _bigConfetti,
          blastDirectionality: BlastDirectionality.explosive,
          numberOfParticles: 40,
          colors: AppColors.bubbles,
        ),
      ),
    ]);
  }
}

/// Call on every correct answer. Returns false when the level just ended
/// (won), so the game should not start another question.
Future<bool> rewardCorrect(
  BuildContext context,
  GlobalKey<CelebrationLayerState> layer, {
  bool speakPraise = true,
}) async {
  final s = layer.currentState;
  if (s == null) return false;
  return s.correct(speakPraise: speakPraise);
}

/// Wrong answer: lose a heart and gently say "try again".
void gentleTryAgain(GlobalKey<CelebrationLayerState> layer) => layer.currentState?.wrong();

/// True when the level is over (won or lost).
bool roundOver(GlobalKey<CelebrationLayerState> layer) => layer.currentState?.isOver ?? true;
