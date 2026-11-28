import 'dart:math';

import 'package:flutter/material.dart';

import '../services/storage_service.dart';
import '../services/strings.dart';
import '../services/tts_service.dart';
import '../widgets/app_theme.dart';
import '../widgets/bouncy_button.dart';
import '../widgets/sky_background.dart';
import '../widgets/stars_badge.dart';
import 'game_registry.dart';

/// Level map: 9 islands on a winding path. Win a level to open the next.
class LevelSelectScreen extends StatefulWidget {
  const LevelSelectScreen({super.key, required this.game});
  final GameInfo game;

  @override
  State<LevelSelectScreen> createState() => _LevelSelectScreenState();
}

class _LevelSelectScreenState extends State<LevelSelectScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    TtsService.I.speak(tr('chooseLevel'));
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  void _tap(int level) {
    final g = widget.game;
    if (level > AppState.I.unlocked(g.id)) {
      TtsService.I.speak(tr('locked'));
      return;
    }
    TtsService.I.speak('${tr('level')} $level');
    Navigator.push(context, MaterialPageRoute(builder: (_) => g.builder!(level)));
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.game;
    return Scaffold(
      body: SkyBackground(
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Row(children: [
                BouncyButton(
                  minSize: 72,
                  padding: const EdgeInsets.all(6),
                  color: AppColors.orange,
                  onTap: () => Navigator.pop(context),
                  child: const Icon(Icons.arrow_back_rounded, size: 44, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Row(children: [
                    Container(
                      width: 58,
                      height: 58,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: g.colors),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3),
                      ),
                      child: FittedBox(child: Padding(padding: const EdgeInsets.all(8), child: CardArt(g.art, size: 34))),
                    ),
                    const SizedBox(width: 10),
                    Flexible(child: Text(tr(g.id), overflow: TextOverflow.ellipsis, style: kidText(30))),
                  ]),
                ),
                const StarsBadge(),
              ]),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: AppState.I,
                builder: (context, _) => LayoutBuilder(builder: (context, c) {
                  final landscape = c.maxWidth > c.maxHeight;
                  final cols = landscape ? 5 : 3;
                  final rows = (kLevels / cols).ceil();
                  final cellW = c.maxWidth / cols;
                  final cellH = c.maxHeight / rows;
                  final node = min(min(cellW, cellH) * 0.72, 130.0);
                  // snake order: left->right, then right->left
                  Offset pos(int i) {
                    final r = i ~/ cols;
                    var col = i % cols;
                    if (r.isOdd) col = cols - 1 - col;
                    return Offset((col + 0.5) * cellW, (r + 0.5) * cellH);
                  }

                  final unlocked = AppState.I.unlocked(g.id);
                  return Stack(children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _RoadPainter([for (var i = 0; i < kLevels; i++) pos(i)], unlocked - 1),
                      ),
                    ),
                    for (var i = 0; i < kLevels; i++)
                      Positioned(
                        left: pos(i).dx - node / 2,
                        top: pos(i).dy - node / 2,
                        child: GestureDetector(
                          onTap: () => _tap(i + 1),
                          child: AnimatedBuilder(
                            animation: _pulse,
                            builder: (_, child) => Transform.scale(
                              scale: i + 1 == unlocked ? 1 + 0.07 * _pulse.value : 1,
                              child: child,
                            ),
                            child: _LevelNode(
                              level: i + 1,
                              size: node,
                              colors: g.colors,
                              locked: i + 1 > unlocked,
                              current: i + 1 == unlocked,
                              stars: AppState.I.levelStars(g.id, i + 1),
                            ),
                          ),
                        ),
                      ),
                  ]);
                }),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _LevelNode extends StatelessWidget {
  const _LevelNode({
    required this.level,
    required this.size,
    required this.colors,
    required this.locked,
    required this.current,
    required this.stars,
  });
  final int level;
  final double size;
  final List<Color> colors;
  final bool locked, current;
  final int stars;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: locked ? [Colors.grey.shade300, Colors.grey.shade500] : colors,
            ),
            border: Border.all(color: current ? AppColors.yellow : Colors.white, width: current ? 7 : 5),
            boxShadow: [
              BoxShadow(
                color: current ? const Color(0xAAFFD23F) : const Color(0x33000000),
                blurRadius: current ? 20 : 8,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: FittedBox(
            child: Padding(
              padding: EdgeInsets.all(size * 0.2),
              child: locked
                  ? const Text('🔒', style: TextStyle(fontSize: 40))
                  : Text('$level', style: kidText(48, color: Colors.white)),
            ),
          ),
        ),
        if (!locked)
          Positioned(
            bottom: -size * 0.12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
              child: Text(
                '${'⭐' * stars}${'☆' * (3 - stars)}',
                style: TextStyle(fontSize: size * 0.16, color: Colors.grey.shade400),
              ),
            ),
          ),
      ]),
    );
  }
}

class _RoadPainter extends CustomPainter {
  _RoadPainter(this.pts, this.done);
  final List<Offset> pts;
  final int done;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < pts.length - 1; i++) {
      final paint = Paint()..color = i < done ? const Color(0xFFFFB703) : Colors.white.withOpacity(0.85);
      for (var k = 1; k < 8; k++) {
        canvas.drawCircle(Offset.lerp(pts[i], pts[i + 1], k / 8)!, 6, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RoadPainter old) => old.done != done || old.pts.first != pts.first;
}
