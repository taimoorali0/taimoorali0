import 'dart:math';

import 'package:flutter/material.dart';

import '../services/strings.dart';
import '../services/tts_service.dart';
import '../widgets/app_theme.dart';
import '../widgets/bouncy_button.dart';
import '../widgets/celebration_layer.dart';
import '../widgets/game_scaffold.dart';
import '../widgets/trace_board.dart';

/// Pre-writing practice: follow dotted lines from the ladybug to the flower.
/// Level 1: straight lines, Level 2: curves & zigzags, Level 3: loops & spirals.
class LineTraceGame extends StatefulWidget {
  const LineTraceGame({super.key, required this.level});
  final int level;

  /// Difficulty tier 1-3 (levels 1-3, 4-6, 7-9).
  int get t => (level + 2) ~/ 3;

  @override
  State<LineTraceGame> createState() => _LineTraceGameState();
}

Path _poly(List<double> p) {
  final path = Path()..moveTo(p[0], p[1]);
  for (var i = 2; i < p.length; i += 2) {
    path.lineTo(p[i], p[i + 1]);
  }
  return path;
}

Path _param(Offset Function(double t) f, {int steps = 160}) {
  final first = f(0);
  final path = Path()..moveTo(first.dx, first.dy);
  for (var i = 1; i <= steps; i++) {
    final p = f(i / steps);
    path.lineTo(p.dx, p.dy);
  }
  return path;
}

List<Path> _paths(int level) {
  switch (level) {
    case 1:
      return [
        _poly([12, 50, 88, 50]),
        _poly([50, 12, 50, 88]),
        _poly([15, 85, 85, 15]),
        _poly([15, 15, 85, 85]),
        _poly([15, 30, 85, 30, 85, 75]),
        _poly([20, 80, 20, 20, 80, 20]),
      ];
    case 2:
      return [
        _poly([10, 70, 30, 30, 50, 70, 70, 30, 90, 70]),
        Path()
          ..moveTo(10, 50)
          ..quadraticBezierTo(25, 15, 40, 50)
          ..quadraticBezierTo(55, 85, 70, 50)
          ..quadraticBezierTo(82, 22, 92, 45),
        Path()
          ..moveTo(15, 78)
          ..cubicTo(15, 8, 85, 8, 85, 78),
        _poly([10, 85, 10, 65, 30, 65, 30, 45, 50, 45, 50, 25, 70, 25, 70, 10, 90, 10]),
        Path()
          ..moveTo(15, 20)
          ..cubicTo(90, 20, 10, 80, 85, 80),
        _poly([10, 80, 30, 25, 50, 80, 70, 25, 90, 80]),
      ];
    default:
      return [
        _param((t) => Offset(50 + 34 * cos(t * 2 * pi), 50 + 34 * sin(t * 2 * pi))),
        _param((t) {
          final a = t * 5 * pi;
          final r = 6 + 34 * t;
          return Offset(50 + r * cos(a), 50 + r * sin(a));
        }),
        _param((t) => Offset(14 + 72 * t - 9 * sin(t * 8 * pi), 50 + 16 * cos(t * 8 * pi))),
        _param((t) {
          // heart
          final a = t * 2 * pi;
          final x = 16 * pow(sin(a), 3);
          final y = 13 * cos(a) - 5 * cos(2 * a) - 2 * cos(3 * a) - cos(4 * a);
          return Offset(50 + x * 2.2, 48 - y * 2.2);
        }),
        _param((t) => Offset(12 + 76 * t, 50 + 25 * sin(t * 4 * pi))),
        _param((t) {
          // figure eight
          final a = t * 2 * pi;
          return Offset(50 + 36 * sin(a), 50 + 30 * sin(a) * cos(a));
        }),
      ];
  }
}

class _LineTraceGameState extends State<LineTraceGame> {
  final _layer = GlobalKey<CelebrationLayerState>();
  final _board = GlobalKey<TraceBoardState>();
  late final List<Path> paths = _paths(widget.t);
  int index = 0;
  late TraceShape shape = PathShape(paths[0]);
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _speak();
  }

  void _speak() => TtsService.I.speak(tr('lineQ'));

  void _next() {
    setState(() {
      index = (index + 1) % paths.length;
      shape = PathShape(paths[index]);
      busy = false;
    });
  }

  Future<void> _done() async {
    if (busy) return;
    busy = true;
    if (!await rewardCorrect(context, _layer)) return;
    await Future.delayed(const Duration(milliseconds: 1400));
    if (mounted) _next();
  }

  @override
  Widget build(BuildContext context) {
    final tools = [
      BouncyButton(
        color: AppColors.red,
        onTap: () => _board.currentState?.reset(),
        child: const Icon(Icons.refresh_rounded, size: 46, color: Colors.white),
      ),
      const SizedBox(width: 12, height: 12),
      BouncyButton(
        color: AppColors.green,
        onTap: _next,
        child: const Icon(Icons.chevron_right_rounded, size: 50, color: Colors.white),
      ),
    ];
    final board = Padding(
      padding: const EdgeInsets.all(12),
      child: Center(child: TraceBoard(key: _board, shape: shape, ink: AppColors.teal, onDone: _done, onMiss: () => gentleTryAgain(_layer))),
    );
    return GameScaffold(
      emoji: '🐞',
      title: tr('lines'),
      color: AppColors.teal,
      onRepeat: _speak,
      body: CelebrationLayer(
        key: _layer,
        game: 'lines',
        level: widget.level,
        child: LayoutBuilder(builder: (context, c) {
          final landscape = c.maxWidth > c.maxHeight;
          return landscape
              ? Row(children: [
                  Expanded(child: board),
                  Padding(padding: const EdgeInsets.all(16), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: tools)),
                ])
              : Column(children: [
                  Expanded(child: board),
                  Padding(padding: const EdgeInsets.only(bottom: 16), child: Row(mainAxisAlignment: MainAxisAlignment.center, children: tools)),
                ]);
        }),
      ),
    );
  }
}
