import 'dart:math';

import 'package:flutter/material.dart';

import '../services/game_utils.dart';
import '../services/sound_service.dart';
import '../services/strings.dart';
import '../services/tts_service.dart';
import '../widgets/app_theme.dart';
import '../widgets/bouncy_button.dart';
import '../widgets/celebration_layer.dart';
import '../widgets/game_scaffold.dart';

/// Game 4: memory cards. Level 1: 4 pairs, Level 2: 6, Level 3: 8.
/// Every pair found counts as one correct answer.
class MemoryGame extends StatefulWidget {
  const MemoryGame({super.key, required this.level});
  final int level;

  @override
  State<MemoryGame> createState() => _MemoryGameState();
}

class _CardData {
  _CardData(this.emoji);
  final String emoji;
  bool faceUp = false;
  bool matched = false;
}

class _MemoryGameState extends State<MemoryGame> {
  final _layer = GlobalKey<CelebrationLayerState>();

  static const themes = {
    '🐶': ['🐶', '🐱', '🐰', '🦁', '🐼', '🐸', '🐵', '🐯', '🐮', '🐷'],
    '🍎': ['🍎', '🍌', '🍇', '🍓', '🍉', '🍍', '🍒', '🥝', '🍑', '🍐'],
    '🚗': ['🚗', '🚌', '🚓', '🚑', '🚒', '🚜', '✈️', '🚀', '🚲', '🚂'],
  };

  String theme = '🐶';
  List<_CardData> cards = [];
  int? first;
  bool busy = false;

  int get pairs => const [4, 6, 8][widget.level - 1];

  @override
  void initState() {
    super.initState();
    _deal();
  }

  void _deal() {
    final pics = List.of(themes[theme]!)..shuffle(rnd);
    final chosen = pics.take(pairs).toList();
    cards = [for (final e in [...chosen, ...chosen]) _CardData(e)]..shuffle(rnd);
    first = null;
    busy = false;
    if (mounted) setState(() {});
    TtsService.I.speak(tr('memoryQ'));
  }

  Future<void> _tap(int i) async {
    final c = cards[i];
    if (busy || c.faceUp || c.matched) return;
    SoundService.I.pop();
    setState(() => c.faceUp = true);
    if (first == null) {
      first = i;
      return;
    }
    final a = cards[first!];
    first = null;
    if (a.emoji == c.emoji) {
      setState(() {
        a.matched = true;
        c.matched = true;
      });
      await rewardCorrect(context, _layer, 'memory', widget.level);
      if (cards.every((x) => x.matched)) {
        await Future.delayed(const Duration(milliseconds: 1200));
        TtsService.I.speak(tr('allMatched'));
        _layer.currentState?.celebrate();
        await Future.delayed(const Duration(milliseconds: 2200));
        if (mounted) _deal();
      }
    } else {
      busy = true;
      await Future.delayed(const Duration(milliseconds: 900));
      if (!mounted) return;
      setState(() {
        a.faceUp = false;
        c.faceUp = false;
        busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      emoji: '🃏',
      color: AppColors.blue,
      onRepeat: () => TtsService.I.speak(tr('memoryQ')),
      body: CelebrationLayer(
        key: _layer,
        child: Column(children: [
          // Theme picker: animals / fruits / vehicles
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (final t in themes.keys)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: BouncyButton(
                  minSize: 72,
                  padding: const EdgeInsets.all(6),
                  color: t == theme ? AppColors.yellow : Colors.white,
                  onTap: () {
                    theme = t;
                    _deal();
                  },
                  child: Text(t, style: const TextStyle(fontSize: 40)),
                ),
              ),
          ]),
          Expanded(
            child: LayoutBuilder(builder: (context, c) {
              const gap = 10.0;
              final n = cards.length;
              var bestCols = 2;
              var best = 0.0;
              for (var cols = 2; cols <= 8; cols++) {
                final rows = (n / cols).ceil();
                final s = min((c.maxWidth - gap * (cols + 1)) / cols,
                    (c.maxHeight - gap * (rows + 1)) / rows);
                if (s > best) {
                  best = s;
                  bestCols = cols;
                }
              }
              final size = best.clamp(60.0, 200.0);
              return Center(
                child: SizedBox(
                  width: bestCols * size + (bestCols - 1) * gap,
                  child: Wrap(spacing: gap, runSpacing: gap, children: [
                    for (var i = 0; i < n; i++)
                      SizedBox(
                        width: size,
                        height: size,
                        child: GestureDetector(
                          onTap: () => _tap(i),
                          child: _FlipCard(card: cards[i]),
                        ),
                      ),
                  ]),
                ),
              );
            }),
          ),
        ]),
      ),
    );
  }
}

class _FlipCard extends StatelessWidget {
  const _FlipCard({required this.card});
  final _CardData card;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: card.faceUp || card.matched ? 1.0 : 0.0),
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
      builder: (_, v, __) {
        final front = v > 0.5;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0015)
            ..rotateY(v * pi),
          child: front
              ? Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.rotationY(pi),
                  child: _face(),
                )
              : _back(),
        );
      },
    );
  }

  Widget _back() => Container(
        decoration: BoxDecoration(
          color: AppColors.purple,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white, width: 4),
          boxShadow: [BoxShadow(color: AppColors.darker(AppColors.purple), offset: const Offset(0, 5))],
        ),
        alignment: Alignment.center,
        child: const FittedBox(child: Text('❓', style: TextStyle(fontSize: 60))),
      );

  Widget _face() => Container(
        decoration: BoxDecoration(
          color: card.matched ? const Color(0xFFFFF3B0) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: card.matched ? AppColors.yellow : AppColors.blue, width: 4),
        ),
        child: Stack(alignment: Alignment.center, children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: FittedBox(child: Text(card.emoji, style: const TextStyle(fontSize: 80))),
          ),
          if (card.matched) const Positioned.fill(child: _Sparkle()),
        ]),
      );
}

/// Twinkling sparkles on matched cards.
class _Sparkle extends StatefulWidget {
  const _Sparkle();
  @override
  State<_Sparkle> createState() => _SparkleState();
}

class _SparkleState extends State<_Sparkle> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) {
          final t = _c.value;
          double o(double phase) => (sin((t + phase) * 2 * pi) + 1) / 2;
          return Stack(children: [
            Positioned(top: 2, left: 4, child: Opacity(opacity: o(0), child: const Text('✨', style: TextStyle(fontSize: 22)))),
            Positioned(bottom: 2, right: 4, child: Opacity(opacity: o(0.33), child: const Text('✨', style: TextStyle(fontSize: 22)))),
            Positioned(top: 2, right: 6, child: Opacity(opacity: o(0.66), child: const Text('⭐', style: TextStyle(fontSize: 16)))),
          ]);
        },
      ),
    );
  }
}
