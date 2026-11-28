import 'package:flutter/material.dart';

import '../services/game_utils.dart';
import '../services/strings.dart';
import '../services/tts_service.dart';
import '../widgets/app_theme.dart';
import '../widgets/celebration_layer.dart';
import '../widgets/choice_bubbles.dart';
import '../widgets/game_scaffold.dart';

/// Mixed test: find a letter, find a number, or count pictures.
class QuizGame extends StatefulWidget {
  const QuizGame({super.key, required this.level});
  final int level;

  /// Difficulty tier 1-3 (levels 1-3, 4-6, 7-9).
  int get t => (level + 2) ~/ 3;

  @override
  State<QuizGame> createState() => _QuizGameState();
}

enum _Kind { letter, number, count }

class _QuizGameState extends State<QuizGame> {
  final _layer = GlobalKey<CelebrationLayerState>();
  late _Kind kind;
  late String answer;
  late List<String> options;
  String picture = '';
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _next();
  }

  void _next() {
    kind = _Kind.values[rnd.nextInt(3)];
    final maxN = const [5, 10, 20][widget.t - 1];
    final nOpts = widget.t == 1 ? 3 : 4;
    switch (kind) {
      case _Kind.letter:
        final pool = (widget.t == 3 ? lowerAZ : upperAZ).split('');
        answer = pool[rnd.nextInt(pool.length)];
        options = pickWithAnswer(pool, answer, nOpts);
      case _Kind.number:
        final pool = [for (var i = 0; i <= maxN; i++) '$i'];
        answer = pool[rnd.nextInt(pool.length)];
        options = pickWithAnswer(pool, answer, nOpts);
      case _Kind.count:
        final n = 1 + rnd.nextInt(widget.t == 3 ? 12 : maxN);
        answer = '$n';
        picture = countingObjects[rnd.nextInt(countingObjects.length)] * n;
        options = [for (final o in makeOptions(n)) '$o'];
    }
    busy = false;
    if (mounted) setState(() {});
    _speak();
  }

  String get question => switch (kind) {
        _Kind.letter => tr('findLetter', {'x': answer}),
        _Kind.number => tr('findNumber', {'x': answer}),
        _Kind.count => tr('howMany'),
      };

  void _speak() => TtsService.I.speak(question);

  Future<void> _right(String _) async {
    busy = true;
    if (!await rewardCorrect(context, _layer)) return;
    await Future.delayed(const Duration(milliseconds: 1400));
    if (mounted) _next();
  }

  @override
  Widget build(BuildContext context) {
    final top = kind == _Kind.count
        ? SizedBox(
            width: 420,
            child: Wrap(alignment: WrapAlignment.center, children: [
              for (final ch in picture.characters) Text(ch, style: const TextStyle(fontSize: 46)),
            ]),
          )
        : Row(mainAxisSize: MainAxisSize.min, children: [
            const Text('🔍', style: TextStyle(fontSize: 64)),
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(30),
                boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 8, offset: Offset(0, 4))],
              ),
              child: Text(answer, style: kidText(80, color: AppColors.purple)),
            ),
          ]);
    return GameScaffold(
      emoji: '📝',
      title: tr('quiz'),
      color: AppColors.red,
      onRepeat: _speak,
      body: CelebrationLayer(
        key: _layer,
        game: 'quiz',
        level: widget.level,
        child: Column(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          Flexible(child: Padding(padding: const EdgeInsets.all(8), child: FittedBox(child: top))),
          ChoiceBubbles(
            key: ValueKey('$kind$answer${options.join()}'),
            options: options,
            correct: answer,
            enabled: !busy,
            onCorrect: _right,
            onWrong: () => gentleTryAgain(_layer),
          ),
        ]),
      ),
    );
  }
}
