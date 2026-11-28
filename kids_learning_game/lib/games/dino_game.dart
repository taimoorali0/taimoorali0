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

/// Counting: hatch exactly N dinosaur eggs.
/// Level 1: 1-5 of 6 eggs, Level 2: 3-10 of 10, Level 3: 6-15 of 15.
class DinoGame extends StatefulWidget {
  const DinoGame({super.key, required this.level});
  final int level;

  /// Difficulty tier 1-3 (levels 1-3, 4-6, 7-9).
  int get t => (level + 2) ~/ 3;

  @override
  State<DinoGame> createState() => _DinoGameState();
}

class _DinoGameState extends State<DinoGame> {
  final _layer = GlobalKey<CelebrationLayerState>();
  static const dinos = ['🦖', '🦕', '🐊', '🐢', '🐉', '🦎'];
  late int target, eggs;
  late List<bool> hatched;
  late List<String> babies;
  late List<Color> eggColors;
  bool busy = false;

  int get count => hatched.where((h) => h).length;

  @override
  void initState() {
    super.initState();
    _round();
  }

  void _round() {
    final (lo, hi, n) = [(1, 5, 6), (3, 10, 10), (6, 15, 15)][widget.t - 1];
    eggs = n;
    target = lo + rnd.nextInt(hi - lo + 1);
    hatched = List.filled(eggs, false);
    babies = [for (var i = 0; i < eggs; i++) dinos[rnd.nextInt(dinos.length)]];
    const palette = [Color(0xFFFFF3C4), Color(0xFFD8F5D0), Color(0xFFDDEBFF), Color(0xFFFFDDE8)];
    eggColors = [for (var i = 0; i < eggs; i++) palette[rnd.nextInt(palette.length)]];
    busy = false;
    if (mounted) setState(() {});
    _speak();
  }

  void _speak() => TtsService.I.speak(tr('dinoQ', {'n': target}));

  /// Tap an egg to hatch it; tap a baby to put it back.
  void _tap(int i) {
    if (busy) return;
    SoundService.I.pop();
    setState(() => hatched[i] = !hatched[i]);
    TtsService.I.speak('$count');
  }

  /// Rule: hatch EXACTLY the asked number, then press the check button.
  Future<void> _check() async {
    if (busy) return;
    if (count != target) {
      gentleTryAgain(_layer);
      setState(() => hatched = List.filled(eggs, false));
      return;
    }
    busy = true;
    if (!await rewardCorrect(context, _layer)) return;
    await Future.delayed(const Duration(milliseconds: 1800));
    if (mounted) _round();
  }

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      emoji: '🦖',
      title: tr('dino'),
      color: AppColors.green,
      onRepeat: _speak,
      body: CelebrationLayer(
        key: _layer,
        game: 'dino',
        level: widget.level,
        child: Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Flexible(child: Container(
            margin: const EdgeInsets.all(8),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(30),
              boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 8, offset: Offset(0, 4))],
            ),
            child: FittedBox(
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Text('🥚 → 🦖  ', style: TextStyle(fontSize: 32)),
                Text('$target', style: kidText(54, color: AppColors.green)),
                Text('   ($count)', style: kidText(28, color: Colors.grey)),
              ]),
            ),
          )),
          BouncyButton(
            color: AppColors.green,
            onTap: _check,
            child: const Icon(Icons.check_rounded, size: 52, color: Colors.white),
          ),
          ]),
          Expanded(
            child: LayoutBuilder(builder: (context, c) {
              const gap = 12.0;
              var best = 0.0;
              var cols = 2;
              for (var k = 2; k <= 8; k++) {
                final rows = (eggs / k).ceil();
                final s = min((c.maxWidth - gap * (k + 1)) / k, (c.maxHeight - gap * (rows + 1)) / rows / 1.2);
                if (s > best) {
                  best = s;
                  cols = k;
                }
              }
              final w = best.clamp(50.0, 150.0);
              return Center(
                child: SizedBox(
                  width: cols * w + (cols - 1) * gap,
                  child: Wrap(spacing: gap, runSpacing: gap, children: [
                    for (var i = 0; i < eggs; i++)
                      GestureDetector(
                        onTap: () => _tap(i),
                        child: SizedBox(
                          width: w,
                          height: w * 1.2,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 400),
                            transitionBuilder: (child, a) => ScaleTransition(
                                scale: CurvedAnimation(parent: a, curve: Curves.elasticOut), child: child),
                            child: hatched[i]
                                ? FittedBox(key: const ValueKey('d'), child: Text(babies[i], style: const TextStyle(fontSize: 90)))
                                : CustomPaint(key: const ValueKey('e'), size: Size(w, w * 1.2), painter: _EggPainter(eggColors[i])),
                          ),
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

class _EggPainter extends CustomPainter {
  _EggPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final egg = Path()
      ..moveTo(w / 2, h * 0.04)
      ..cubicTo(w * 0.95, h * 0.04, w * 0.98, h * 0.96, w / 2, h * 0.96)
      ..cubicTo(w * 0.02, h * 0.96, w * 0.05, h * 0.04, w / 2, h * 0.04)
      ..close();
    canvas.drawPath(
        egg,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.35, -0.4),
            colors: [Colors.white, color, AppColors.darker(color, 0.12)],
            stops: const [0, 0.6, 1],
          ).createShader(Offset.zero & s));
    final spot = Paint()..color = AppColors.darker(color, 0.2).withOpacity(0.5);
    canvas.drawCircle(Offset(w * 0.35, h * 0.55), w * 0.07, spot);
    canvas.drawCircle(Offset(w * 0.62, h * 0.38), w * 0.05, spot);
    canvas.drawCircle(Offset(w * 0.6, h * 0.72), w * 0.08, spot);
    canvas.drawPath(
        egg,
        Paint()
          ..color = AppColors.darker(color, 0.3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3);
  }

  @override
  bool shouldRepaint(covariant _EggPainter old) => old.color != color;
}
