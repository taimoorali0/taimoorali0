import 'package:flutter/material.dart';

import '../services/game_utils.dart';
import '../services/strings.dart';
import '../services/tts_service.dart';
import '../widgets/app_theme.dart';
import '../widgets/bouncy_button.dart';
import '../widgets/celebration_layer.dart';
import '../widgets/game_scaffold.dart';
import '../widgets/trace_board.dart';

enum TraceMode { upper, lower, numbers }

/// Trace capital letters, small letters or numbers with a finger.
/// Levels split the set into three parts (numbers: 1-5, 6-10, 11-20).
class TraceGame extends StatefulWidget {
  const TraceGame({super.key, required this.mode, required this.level});
  final TraceMode mode;
  final int level;

  /// Difficulty tier 1-3 (levels 1-3, 4-6, 7-9).
  int get t => (level + 2) ~/ 3;

  String get id => switch (mode) {
        TraceMode.upper => 'traceUpper',
        TraceMode.lower => 'traceLower',
        TraceMode.numbers => 'numbers',
      };

  @override
  State<TraceGame> createState() => _TraceGameState();
}

class _TraceGameState extends State<TraceGame> {
  final _layer = GlobalKey<CelebrationLayerState>();
  final _board = GlobalKey<TraceBoardState>();
  late final List<String> items = _items();
  int index = 0;
  late TraceShape shape;
  bool busy = false;

  List<String> _items() {
    if (widget.mode == TraceMode.numbers) {
      final ranges = [(1, 5), (6, 10), (11, 20)];
      final (a, b) = ranges[widget.t - 1];
      return [for (var i = a; i <= b; i++) '$i'];
    }
    final src = widget.mode == TraceMode.upper ? upperAZ : lowerAZ;
    final parts = [src.substring(0, 9), src.substring(9, 18), src.substring(18)];
    return parts[widget.t - 1].split('');
  }

  String get current => items[index];

  @override
  void initState() {
    super.initState();
    shape = GlyphShape(current);
    _speak();
  }

  void _speak() {
    final w = letterWords[current.toUpperCase()];
    TtsService.I.speakAll([
      (tr('traceQ', {'x': current}), null),
      if (w != null) ('${current.toUpperCase()} is for ${w.$1}', 'en'),
    ]);
  }

  void _go(int delta) {
    setState(() {
      index = (index + delta) % items.length;
      if (index < 0) index += items.length;
      shape = GlyphShape(current);
      busy = false;
    });
    _speak();
  }

  Future<void> _done() async {
    if (busy) return;
    busy = true;
    if (!await rewardCorrect(context, _layer)) return;
    await Future.delayed(const Duration(milliseconds: 1500));
    if (mounted) _go(1);
  }

  @override
  Widget build(BuildContext context) {
    final w = letterWords[current.toUpperCase()];
    final color = switch (widget.mode) {
      TraceMode.upper => AppColors.pink,
      TraceMode.lower => AppColors.purple,
      TraceMode.numbers => AppColors.blue,
    };
    final side = Column(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
      if (widget.mode != TraceMode.numbers && w != null)
        Text(w.$2, style: const TextStyle(fontSize: 70)),
      if (widget.mode == TraceMode.numbers)
        SizedBox(
          width: 200,
          child: Wrap(alignment: WrapAlignment.center, children: [
            for (var i = 0; i < int.parse(current); i++)
              const Text('⭐', style: TextStyle(fontSize: 22)),
          ]),
        ),
      const SizedBox(height: 12),
      Row(mainAxisSize: MainAxisSize.min, children: [
        BouncyButton(
          color: AppColors.orange,
          onTap: () => _go(-1),
          child: const Icon(Icons.chevron_left_rounded, size: 50, color: Colors.white),
        ),
        const SizedBox(width: 10),
        BouncyButton(
          color: AppColors.red,
          onTap: () => _board.currentState?.reset(),
          child: const Icon(Icons.refresh_rounded, size: 46, color: Colors.white),
        ),
        const SizedBox(width: 10),
        BouncyButton(
          color: AppColors.green,
          onTap: () => _go(1),
          child: const Icon(Icons.chevron_right_rounded, size: 50, color: Colors.white),
        ),
      ]),
    ]);
    final board = Padding(
      padding: const EdgeInsets.all(12),
      child: Center(
        child: TraceBoard(key: _board, shape: shape, ink: color, onDone: _done, onMiss: () => gentleTryAgain(_layer)),
      ),
    );
    return GameScaffold(
      emoji: '✍️',
      title: tr(widget.id),
      color: color,
      onRepeat: _speak,
      body: CelebrationLayer(
        key: _layer,
        game: widget.id,
        level: widget.level,
        child: LayoutBuilder(builder: (context, c) {
          final landscape = c.maxWidth > c.maxHeight;
          return landscape
              ? Row(children: [Expanded(child: board), Padding(padding: const EdgeInsets.all(16), child: side)])
              : Column(children: [Expanded(child: board), Padding(padding: const EdgeInsets.only(bottom: 16), child: side)]);
        }),
      ),
    );
  }
}
