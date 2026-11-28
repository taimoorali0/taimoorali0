import 'dart:math';

import 'package:flutter/material.dart';

import '../services/storage_service.dart';
import '../services/strings.dart';
import '../services/tts_service.dart';
import '../widgets/app_theme.dart';
import '../widgets/game_scaffold.dart';
import 'game_registry.dart';

/// Guided learning path: steps unlock one by one.
/// A step is done when its level is won.
class CurriculumScreen extends StatefulWidget {
  const CurriculumScreen({super.key});
  @override
  State<CurriculumScreen> createState() => _CurriculumScreenState();
}

const List<(String, int)> curriculumSteps = [
  ('colors', 1), ('colors', 4),
  ('traceUpper', 1), ('lines', 1), ('pop', 1), ('dino', 1),
  ('missing', 1), ('numbers', 1), ('match', 1), ('words', 1),
  ('addition', 1), ('memory', 1), ('quiz', 1), ('traceLower', 1),
  ('traceUpper', 4), ('lines', 4), ('pop', 4), ('missing', 4),
  ('numbers', 4), ('match', 4), ('words', 4), ('dino', 4),
  ('addition', 4), ('multiplication', 1), ('quiz', 4), ('traceLower', 4),
  ('traceUpper', 7), ('lines', 7), ('pop', 7), ('missing', 7),
  ('match', 7), ('words', 7), ('addition', 7), ('quiz', 7),
];

class _CurriculumScreenState extends State<CurriculumScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);

  int get step => AppState.I.getInt('curr_step');

  @override
  void initState() {
    super.initState();
    TtsService.I.speak(tr('currQ'));
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _open(int i) async {
    if (i > step) {
      TtsService.I.speak(tr('locked'));
      return;
    }
    final (id, level) = curriculumSteps[i];
    final g = gameById(id);
    TtsService.I.speak(tr(id));
    await Navigator.push(context, MaterialPageRoute(builder: (_) => g.builder!(level)));
    // A step is done when that level has been won (at least 1 star).
    if (AppState.I.levelStars(id, level) > 0 && i == step && step < curriculumSteps.length) {
      await AppState.I.setInt('curr_step', step + 1);
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      emoji: '🏫',
      title: tr('curriculum'),
      color: AppColors.green,
      onRepeat: () => TtsService.I.speak(tr('currQ')),
      body: LayoutBuilder(builder: (context, c) {
        final landscape = c.maxWidth > c.maxHeight;
        const node = 96.0;
        const spacing = 130.0;
        final n = curriculumSteps.length;
        // Winding path: nodes go along the main axis and sway across.
        List<Offset> positions(double cross) => [
              for (var i = 0; i < n; i++)
                landscape
                    ? Offset(80 + i * spacing, cross / 2 + sin(i * 0.9) * (cross / 2 - node))
                    : Offset(cross / 2 + sin(i * 0.9) * (cross / 2 - node), 80 + i * spacing),
            ];
        final cross = landscape ? c.maxHeight : c.maxWidth;
        final pos = positions(cross);
        final length = 160 + (n - 1) * spacing;
        return SingleChildScrollView(
          scrollDirection: landscape ? Axis.horizontal : Axis.vertical,
          child: SizedBox(
            width: landscape ? length : c.maxWidth,
            height: landscape ? c.maxHeight : length,
            child: Stack(children: [
              Positioned.fill(child: CustomPaint(painter: _PathPainter(pos, step))),
              for (var i = 0; i < n; i++)
                Positioned(
                  left: pos[i].dx - node / 2,
                  top: pos[i].dy - node / 2,
                  child: GestureDetector(
                    onTap: () => _open(i),
                    child: AnimatedBuilder(
                      animation: _pulse,
                      builder: (_, child) => Transform.scale(
                          scale: i == step ? 1 + 0.08 * _pulse.value : 1, child: child),
                      child: _Node(index: i, state: i < step ? 2 : (i == step ? 1 : 0), size: node),
                    ),
                  ),
                ),
            ]),
          ),
        );
      }),
    );
  }
}

class _Node extends StatelessWidget {
  const _Node({required this.index, required this.state, required this.size});
  final int index;
  final int state; // 0 locked, 1 current, 2 done
  final double size;

  @override
  Widget build(BuildContext context) {
    final g = gameById(curriculumSteps[index].$1);
    final colors = state == 0 ? [Colors.grey.shade300, Colors.grey.shade500] : g.colors;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
        border: Border.all(color: state == 1 ? AppColors.yellow : Colors.white, width: state == 1 ? 7 : 5),
        boxShadow: [
          BoxShadow(color: state == 1 ? AppColors.yellow.withOpacity(0.7) : const Color(0x33000000), blurRadius: state == 1 ? 18 : 6, offset: const Offset(0, 4)),
        ],
      ),
      child: Stack(alignment: Alignment.center, children: [
        FittedBox(child: Padding(padding: const EdgeInsets.all(14), child: CardArt(g.art, size: 50))),
        Positioned(
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
            child: Text(state == 0 ? '🔒' : (state == 2 ? '⭐' : '${index + 1}'), style: kidText(16, color: AppColors.navy)),
          ),
        ),
      ]),
    );
  }
}

class _PathPainter extends CustomPainter {
  _PathPainter(this.pts, this.step);
  final List<Offset> pts;
  final int step;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < pts.length - 1; i++) {
      final paint = Paint()
        ..color = i < step ? AppColors.orange : AppColors.teal.withOpacity(0.35)
        ..strokeWidth = 14
        ..strokeCap = StrokeCap.round;
      final a = pts[i], b = pts[i + 1];
      // dotted road
      const dots = 7;
      for (var k = 1; k < dots; k++) {
        canvas.drawCircle(Offset.lerp(a, b, k / dots)!, 7, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PathPainter old) => old.step != step;
}
