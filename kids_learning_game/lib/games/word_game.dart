import 'package:flutter/material.dart';

import '../services/game_utils.dart';
import '../services/strings.dart';
import '../services/tts_service.dart';
import '../widgets/app_theme.dart';
import '../widgets/bouncy_button.dart';
import '../widgets/celebration_layer.dart';
import '../widgets/game_scaffold.dart';
import '../widgets/shake.dart';
import 'word_data.dart';

/// Game 3: guess the missing letter. Drag a letter onto the blank or tap it.
/// Level 1: 3-letter words, Level 2: 4-letter words, Level 3: two blanks.
class WordGame extends StatefulWidget {
  const WordGame({super.key, required this.level});
  final int level;

  /// Difficulty tier 1-3 (levels 1-3, 4-6, 7-9).
  int get t => (level + 2) ~/ 3;

  @override
  State<WordGame> createState() => _WordGameState();
}

class _WordGameState extends State<WordGame> {
  final _layer = GlobalKey<CelebrationLayerState>();
  static const _alphabet = 'ABCDEFGHIJKLMNOPRSTUVWY';

  late WordItem item;
  late List<int> missing; // indexes of blanks, in order
  final Map<int, String> filled = {};
  late List<String> choices;
  final Map<String, int> _shake = {};
  bool busy = false;
  WordItem? _last;

  int? get currentBlank {
    for (final i in missing) {
      if (!filled.containsKey(i)) return i;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _newWord();
  }

  void _newWord() {
    final list = widget.t == 1 ? threeLetterWords : fourLetterWords;
    do {
      item = list[rnd.nextInt(list.length)];
    } while (item == _last);
    _last = item;
    final idx = List.generate(item.word.length, (i) => i)..shuffle(rnd);
    missing = (idx.take(widget.t == 3 ? 2 : 1).toList())..sort();
    filled.clear();
    _shake.clear();
    busy = false;
    _makeChoices();
    if (mounted) setState(() {});
    _speakIntro();
  }

  void _makeChoices() {
    final i = currentBlank;
    if (i == null) return;
    final right = item.word[i];
    final set = <String>{right};
    while (set.length < 3) {
      set.add(_alphabet[rnd.nextInt(_alphabet.length)]);
    }
    choices = set.toList()..shuffle(rnd);
  }

  void _speakIntro() => TtsService.I.speakAll([
        (item.word.toLowerCase(), 'en'),
        (tr('wordQ'), null),
      ]);

  Future<void> _pick(String letter) async {
    final i = currentBlank;
    if (i == null || busy) return;
    if (letter != item.word[i]) {
      setState(() => _shake[letter] = (_shake[letter] ?? 0) + 1);
      gentleTryAgain(_layer);
      return;
    }
    setState(() => filled[i] = letter);
    if (currentBlank != null) {
      // Level 3: one more blank to go.
      setState(_makeChoices);
      TtsService.I.speak(letter, lang: 'en');
      return;
    }
    busy = true;
    // Say the letter, then the whole word, then praise.
    TtsService.I.speakAll([
      (letter, 'en'),
      (item.word.toLowerCase(), 'en'),
      (praise(), null),
    ]);
    if (!await rewardCorrect(context, _layer, speakPraise: false)) return;
    await Future.delayed(const Duration(milliseconds: 2600));
    if (mounted) _newWord();
  }

  Widget _slot(int i, double size) {
    final isBlank = missing.contains(i);
    final letter = isBlank ? filled[i] : item.word[i];
    final box = AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      width: size,
      height: size * 1.15,
      margin: const EdgeInsets.all(6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isBlank
            ? (letter == null ? Colors.white : AppColors.green)
            : AppColors.yellow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: i == currentBlank ? AppColors.purple : Colors.white,
          width: i == currentBlank ? 5 : 3,
        ),
      ),
      child: Text(letter ?? '_',
          style: kidText(size * 0.65,
              color: isBlank && letter != null ? Colors.white : AppColors.dark)),
    );
    if (i != currentBlank) return box;
    return DragTarget<String>(
      onAcceptWithDetails: (d) => _pick(d.data),
      builder: (_, cand, __) =>
          AnimatedScale(scale: cand.isEmpty ? 1 : 1.12, duration: const Duration(milliseconds: 150), child: box),
    );
  }

  Widget _choice(String l, int index) {
    final color = AppColors.bubbles[index % AppColors.bubbles.length];
    final face = Material(
      color: Colors.transparent,
      child: Container(
        width: 96,
        height: 96,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 4),
        ),
        child: Text(l, style: kidText(50, color: Colors.white)),
      ),
    );
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Shake(
        trigger: _shake[l] ?? 0,
        child: Draggable<String>(
          data: l,
          feedback: Transform.scale(scale: 1.15, child: face),
          childWhenDragging: Opacity(opacity: 0.3, child: face),
          onDragStarted: () => TtsService.I.speak(l, lang: 'en'),
          child: BouncyButton(
            width: 96,
            height: 96,
            radius: 60,
            padding: EdgeInsets.zero,
            color: color,
            onTap: () => _pick(l),
            child: Text(l, style: kidText(50, color: Colors.white)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      emoji: '🔤',
      color: AppColors.green,
      onRepeat: _speakIntro,
      body: CelebrationLayer(
        key: _layer,
        game: 'words',
        level: widget.level,
        child: LayoutBuilder(builder: (context, c) {
          final landscape = c.maxWidth > c.maxHeight;
          final picture = GestureDetector(
            onTap: () => TtsService.I.speak(item.word.toLowerCase(), lang: 'en'),
            child: FittedBox(child: Text(item.emoji, style: const TextStyle(fontSize: 160))),
          );
          final word = FittedBox(
            child: Row(children: [
              for (var i = 0; i < item.word.length; i++) _slot(i, 72),
            ]),
          );
          final picks = Wrap(
            alignment: WrapAlignment.center,
            direction: landscape ? Axis.vertical : Axis.horizontal,
            children: [
              for (var i = 0; i < choices.length; i++) _choice(choices[i], i),
            ],
          );
          return landscape
              ? Row(children: [
                  Expanded(
                    child: Column(children: [
                      Expanded(child: Padding(padding: const EdgeInsets.all(8), child: picture)),
                      Padding(padding: const EdgeInsets.all(12), child: word),
                    ]),
                  ),
                  Center(child: picks),
                  const SizedBox(width: 16),
                ])
              : Column(children: [
                  Expanded(child: Padding(padding: const EdgeInsets.all(8), child: picture)),
                  Padding(padding: const EdgeInsets.all(12), child: word),
                  picks,
                  const SizedBox(height: 16),
                ]);
        }),
      ),
    );
  }
}
