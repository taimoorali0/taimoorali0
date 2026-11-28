import 'package:flutter/material.dart';

import '../services/game_utils.dart';
import '../services/strings.dart';
import '../services/tts_service.dart';
import '../widgets/answer_bubbles.dart';
import '../widgets/app_theme.dart';
import '../widgets/celebration_layer.dart';
import '../widgets/count_group.dart';
import '../widgets/game_scaffold.dart';

/// Game 1: picture addition. Level 1 sums <= 5, level 2 <= 10, level 3 <= 20.
class AdditionGame extends StatefulWidget {
  const AdditionGame({super.key, required this.level});
  final int level;

  /// Difficulty tier 1-3 (levels 1-3, 4-6, 7-9).
  int get t => (level + 2) ~/ 3;

  @override
  State<AdditionGame> createState() => _AdditionGameState();
}

class _AdditionGameState extends State<AdditionGame> {
  final _layer = GlobalKey<CelebrationLayerState>();
  late int a, b;
  late String obj;
  late List<int> options;
  Map<int, int> tapOrder = {};
  bool busy = false;

  int get maxSum => const [5, 10, 20][widget.t - 1];
  int get sum => a + b;

  @override
  void initState() {
    super.initState();
    _newQuestion();
  }

  void _newQuestion() {
    final minSum = widget.t == 3 ? 8 : 2;
    final s = minSum + rnd.nextInt(maxSum - minSum + 1);
    a = 1 + rnd.nextInt(s - 1);
    b = s - a;
    obj = countingObjects[rnd.nextInt(countingObjects.length)];
    options = makeOptions(s);
    tapOrder = {};
    busy = false;
    if (mounted) setState(() {});
    _speak();
  }

  void _speak() => TtsService.I.speak(tr('addQ', {'a': a, 'b': b}));

  void _tapItem(int i) {
    if (tapOrder.containsKey(i)) return;
    setState(() => tapOrder[i] = tapOrder.length + 1);
    TtsService.I.speak('${tapOrder[i]}');
  }

  Future<void> _correct() async {
    setState(() => busy = true);
    if (!await rewardCorrect(context, _layer)) return;
    await Future.delayed(const Duration(milliseconds: 1600));
    if (mounted) _newQuestion();
  }

  @override
  Widget build(BuildContext context) {
    final showNumbers = widget.t == 3;
    final itemSize = widget.t == 1 ? 56.0 : (widget.t == 2 ? 46.0 : 38.0);
    return GameScaffold(
      emoji: '🍎➕',
      color: AppColors.red,
      onRepeat: _speak,
      body: CelebrationLayer(
        key: _layer,
        game: 'addition',
        level: widget.level,
        child: LayoutBuilder(builder: (context, c) {
          final landscape = c.maxWidth > c.maxHeight;
          final question = Padding(
            padding: const EdgeInsets.all(12),
            child: FittedBox(
              child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                CountGroup(
                  emoji: obj, start: 0, count: a, tapOrder: tapOrder,
                  onTapItem: _tapItem, itemSize: itemSize,
                  color: const Color(0xFFFFE5E5),
                  label: showNumbers ? '$a' : null,
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text('+', style: kidText(70, color: AppColors.red)),
                ),
                CountGroup(
                  emoji: obj, start: a, count: b, tapOrder: tapOrder,
                  onTapItem: _tapItem, itemSize: itemSize,
                  color: const Color(0xFFE5F1FF),
                  label: showNumbers ? '$b' : null,
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text('= ?', style: kidText(70, color: AppColors.purple)),
                ),
              ]),
            ),
          );
          final counter = Text(
            tapOrder.isEmpty ? '👆' : '👆 ${tapOrder.length}',
            style: kidText(36),
          );
          final answers = AnswerBubbles(
            key: ValueKey('$a+$b'),
            options: options,
            correct: sum,
            enabled: !busy,
            vertical: landscape,
            onCorrect: _correct,
            onWrong: () => gentleTryAgain(_layer),
          );
          return landscape
              ? Row(children: [
                  Expanded(child: Column(children: [Expanded(child: question), counter])),
                  answers,
                  const SizedBox(width: 16),
                ])
              : Column(children: [
                  Expanded(child: question),
                  counter,
                  answers,
                  const SizedBox(height: 16),
                ]);
        }),
      ),
    );
  }
}
