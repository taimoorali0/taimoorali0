import 'dart:math';

import 'package:flutter/material.dart';

import '../services/game_utils.dart';
import '../services/strings.dart';
import '../services/tts_service.dart';
import '../widgets/app_theme.dart';
import '../widgets/celebration_layer.dart';
import '../widgets/game_scaffold.dart';

/// Draw lines between matching items (or tap left then right).
/// Level 1: same picture (3 pairs), Level 2: A↔a (4 pairs), Level 3: picture↔first letter (5 pairs).
class MatchGame extends StatefulWidget {
  const MatchGame({super.key, required this.level});
  final int level;

  /// Difficulty tier 1-3 (levels 1-3, 4-6, 7-9).
  int get t => (level + 2) ~/ 3;

  @override
  State<MatchGame> createState() => _MatchGameState();
}

class _MatchGameState extends State<MatchGame> {
  final _layer = GlobalKey<CelebrationLayerState>();
  static const animals = ['🐶', '🐱', '🐰', '🦁', '🐼', '🐸', '🐵', '🐯', '🐷', '🐮'];

  late List<String> left, right;
  late List<int> answer; // answer[i] = index in right that matches left[i]
  final Map<int, int> done = {};
  int? dragFrom;
  Offset? dragPos;
  int? wrongLeft;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _round();
  }

  void _round() {
    final n = widget.t + 2;
    final letters = (upperAZ.split('')..shuffle(rnd)).take(n).toList();
    switch (widget.t) {
      case 1:
        left = (List.of(animals)..shuffle(rnd)).take(n).toList();
        right = List.of(left);
      case 2:
        left = letters;
        right = [for (final l in letters) l.toLowerCase()];
      default:
        left = [for (final l in letters) letterWords[l]!.$2];
        right = letters;
    }
    final order = List.generate(n, (i) => i)..shuffle(rnd);
    final shuffledRight = [for (final o in order) right[o]];
    answer = [for (var i = 0; i < n; i++) order.indexOf(i)];
    right = shuffledRight;
    done.clear();
    dragFrom = null;
    dragPos = null;
    busy = false;
    if (mounted) setState(() {});
    TtsService.I.speak(tr('matchQ'));
  }

  Future<void> _connect(int l, int r) async {
    if (answer[l] == r) {
      setState(() => done[l] = r);
      if (!await rewardCorrect(context, _layer)) return;
      if (done.length == left.length) {
        busy = true;
        await Future.delayed(const Duration(milliseconds: 1600));
        if (mounted) _round();
      }
    } else {
      setState(() => wrongLeft = l);
      gentleTryAgain(_layer);
      await Future.delayed(const Duration(milliseconds: 500));
      if (mounted) setState(() => wrongLeft = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      emoji: '🔗',
      title: tr('match'),
      color: AppColors.teal,
      onRepeat: () => TtsService.I.speak(tr('matchQ')),
      body: CelebrationLayer(
        key: _layer,
        game: 'match',
        level: widget.level,
        goal: widget.t + 2,
        hearts: 3,
        child: LayoutBuilder(builder: (context, c) {
          final n = left.length;
          final rowH = c.maxHeight / n;
          final size = min(rowH * 0.82, 120.0);
          Offset lc(int i) => Offset(c.maxWidth * 0.2, (i + 0.5) * rowH);
          Offset rc(int i) => Offset(c.maxWidth * 0.8, (i + 0.5) * rowH);
          int? hit(Offset p, Offset Function(int) f) {
            for (var i = 0; i < n; i++) {
              if ((f(i) - p).distance < size * 0.75) return i;
            }
            return null;
          }

          void start(Offset p) {
            if (busy) return;
            final l = hit(p, lc);
            if (l != null && !done.containsKey(l)) {
              setState(() {
                dragFrom = l;
                dragPos = p;
              });
            } else if (dragFrom != null) {
              final r = hit(p, rc);
              final from = dragFrom!;
              setState(() {
                dragFrom = null;
                dragPos = null;
              });
              if (r != null && !done.containsValue(r)) _connect(from, r);
            }
          }

          void end() {
            final p = dragPos;
            final from = dragFrom;
            if (from == null || p == null) return;
            final r = hit(p, rc);
            if (r != null) {
              setState(() {
                dragFrom = null;
                dragPos = null;
              });
              if (!done.containsValue(r)) _connect(from, r);
            }
            // If released elsewhere keep the selection, so tap-tap also works.
          }

          Widget item(String t, Offset center, Color color, {bool selected = false, bool matched = false}) {
            final isText = RegExp(r'^[A-Za-z0-9]+$').hasMatch(t);
            return Positioned(
              left: center.dx - size / 2,
              top: center.dy - size / 2,
              child: AnimatedScale(
                scale: selected ? 1.12 : 1,
                duration: const Duration(milliseconds: 150),
                child: Container(
                  width: size,
                  height: size,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: matched ? const Color(0xFFFFF3B0) : Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: selected ? AppColors.purple : color, width: 6),
                    boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 8, offset: Offset(0, 4))],
                  ),
                  child: FittedBox(
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Text(t, style: isText ? kidText(60, color: color) : const TextStyle(fontSize: 60)),
                    ),
                  ),
                ),
              ),
            );
          }

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (d) => start(d.localPosition),
            onPanUpdate: (d) {
              if (dragFrom != null) setState(() => dragPos = d.localPosition);
            },
            onPanEnd: (_) => end(),
            onTapUp: (d) => start(d.localPosition),
            child: Stack(children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _LinesPainter(
                    lines: [for (final e in done.entries) (lc(e.key), rc(e.value))],
                    active: dragFrom != null && dragPos != null ? (lc(dragFrom!), dragPos!) : null,
                  ),
                ),
              ),
              for (var i = 0; i < n; i++)
                item(left[i], lc(i), wrongLeft == i ? AppColors.red : AppColors.bubbles[i % 6],
                    selected: dragFrom == i, matched: done.containsKey(i)),
              for (var i = 0; i < n; i++)
                item(right[i], rc(i), AppColors.bubbles[(i + 2) % 6], matched: done.containsValue(i)),
            ]),
          );
        }),
      ),
    );
  }
}

class _LinesPainter extends CustomPainter {
  _LinesPainter({required this.lines, this.active});
  final List<(Offset, Offset)> lines;
  final (Offset, Offset)? active;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < lines.length; i++) {
      p.color = AppColors.bubbles[i % 6];
      canvas.drawLine(lines[i].$1, lines[i].$2, p);
    }
    if (active != null) {
      p.color = AppColors.purple.withOpacity(0.7);
      canvas.drawLine(active!.$1, active!.$2, p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
