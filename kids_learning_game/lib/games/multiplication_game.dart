import 'package:flutter/material.dart';

import '../services/game_utils.dart';
import '../services/strings.dart';
import '../services/tts_service.dart';
import '../widgets/answer_bubbles.dart';
import '../widgets/app_theme.dart';
import '../widgets/bouncy_button.dart';
import '../widgets/celebration_layer.dart';
import '../widgets/count_group.dart';
import '../widgets/game_scaffold.dart';

/// Game 2: multiplication as equal groups (baskets of eggs).
/// Level 1: tables of 1-2, Level 2: up to 3, Level 3: up to 5.
class MultiplicationGame extends StatefulWidget {
  const MultiplicationGame({super.key, required this.level});
  final int level;

  /// Difficulty tier 1-3 (levels 1-3, 4-6, 7-9).
  int get t => (level + 2) ~/ 3;

  @override
  State<MultiplicationGame> createState() => _MultiplicationGameState();
}

class _MultiplicationGameState extends State<MultiplicationGame> {
  final _layer = GlobalKey<CelebrationLayerState>();
  static const _items = ['🥚', '🍎', '🍓', '🐤', '⚽', '🍬'];
  late int groups, each;
  late String item;
  late List<int> options;
  Map<int, int> tapOrder = {};
  bool solved = false;

  int get maxTable => const [2, 3, 5][widget.t - 1];
  int get total => groups * each;

  @override
  void initState() {
    super.initState();
    _newQuestion();
  }

  void _newQuestion() {
    final table = 1 + rnd.nextInt(maxTable);
    final other = 1 + rnd.nextInt(widget.t == 1 ? 4 : 5);
    if (rnd.nextBool()) {
      groups = table;
      each = other;
    } else {
      groups = other;
      each = table;
    }
    if (groups == 1 && each == 1) groups = 2;
    item = _items[rnd.nextInt(_items.length)];
    options = makeOptions(total);
    tapOrder = {};
    solved = false;
    if (mounted) setState(() {});
    _speak();
  }

  void _speak() => TtsService.I.speak(tr('mulQ', {'g': groups, 'n': each}));

  void _tapItem(int i) {
    if (tapOrder.containsKey(i)) return;
    setState(() => tapOrder[i] = tapOrder.length + 1);
    TtsService.I.speak('${tapOrder[i]}');
  }

  Future<void> _correct() async {
    setState(() => solved = true);
    if (!await rewardCorrect(context, _layer, speakPraise: false)) return;
    TtsService.I.speakAll([
      (praise(), null),
      (tr('mulSay', {'g': groups, 'n': each, 't': total}), null),
    ]);
  }

  Widget _baskets(double itemSize) {
    return FittedBox(
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: [
          for (var g = 0; g < groups; g++)
            Column(mainAxisSize: MainAxisSize.min, children: [
              CountGroup(
                emoji: item,
                start: g * each,
                count: each,
                tapOrder: tapOrder,
                onTapItem: _tapItem,
                itemSize: itemSize,
                maxCols: each <= 3 ? each : 3,
                color: const Color(0xFFF6E1C3),
              ),
              const Text('🧺', style: TextStyle(fontSize: 34)),
            ]),
        ],
      ),
    );
  }

  Widget _reveal() {
    final sumForm = '${List.filled(groups, each).join(' + ')} = $total';
    return Column(mainAxisSize: MainAxisSize.min, children: [
      FittedBox(child: Text(sumForm, style: kidText(44, color: AppColors.blue))),
      FittedBox(
        child: Text('$groups × $each = $total', style: kidText(56, color: AppColors.red)),
      ),
      const SizedBox(height: 10),
      BouncyButton(
        color: AppColors.green,
        onTap: _newQuestion,
        child: const Icon(Icons.arrow_forward_rounded, size: 56, color: Colors.white),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      emoji: '🧺✖️',
      color: AppColors.orange,
      onRepeat: _speak,
      body: CelebrationLayer(
        key: _layer,
        game: 'multiplication',
        level: widget.level,
        child: LayoutBuilder(builder: (context, c) {
          final landscape = c.maxWidth > c.maxHeight;
          final picture = Padding(
            padding: const EdgeInsets.all(12),
            child: _baskets(widget.t == 3 ? 40 : 50),
          );
          final bottom = solved
              ? _reveal()
              : AnswerBubbles(
                  key: ValueKey('$groups x $each'),
                  options: options,
                  correct: total,
                  vertical: landscape,
                  onCorrect: _correct,
                  onWrong: () => gentleTryAgain(_layer),
                );
          final counter = Text(
              tapOrder.isEmpty ? '👆' : '👆 ${tapOrder.length}', style: kidText(34));
          return landscape
              ? Row(children: [
                  Expanded(child: Column(children: [Expanded(child: picture), counter])),
                  SizedBox(width: solved ? 320 : 130, child: Center(child: bottom)),
                  const SizedBox(width: 12),
                ])
              : Column(children: [
                  Expanded(child: picture),
                  counter,
                  Padding(padding: const EdgeInsets.all(12), child: bottom),
                ]);
        }),
      ),
    );
  }
}
