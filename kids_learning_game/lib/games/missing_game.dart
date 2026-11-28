import 'package:flutter/material.dart';

import '../services/game_utils.dart';
import '../services/strings.dart';
import '../services/tts_service.dart';
import '../widgets/app_theme.dart';
import '../widgets/celebration_layer.dart';
import '../widgets/choice_bubbles.dart';
import '../widgets/game_scaffold.dart';

/// What's missing in the sequence?  A B _ D
/// Level 1: capital letters, Level 2: numbers 1-20, Level 3: small letters with 2 gaps.
class MissingGame extends StatefulWidget {
  const MissingGame({super.key, required this.level});
  final int level;

  /// Difficulty tier 1-3 (levels 1-3, 4-6, 7-9).
  int get t => (level + 2) ~/ 3;

  @override
  State<MissingGame> createState() => _MissingGameState();
}

class _MissingGameState extends State<MissingGame> {
  final _layer = GlobalKey<CelebrationLayerState>();
  late List<String> seq;
  late List<int> gaps;
  final Map<int, String> filled = {};
  late List<String> choices;
  bool busy = false;

  List<String> get pool => switch (widget.t) {
        1 => upperAZ.split(''),
        2 => [for (var i = 1; i <= 20; i++) '$i'],
        _ => lowerAZ.split(''),
      };

  int? get gap {
    for (final g in gaps) {
      if (!filled.containsKey(g)) return g;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _round();
  }

  void _round() {
    final p = pool;
    final len = widget.t == 1 ? 4 : 5;
    final start = rnd.nextInt(p.length - len + 1);
    seq = p.sublist(start, start + len);
    final idx = List.generate(len, (i) => i)..shuffle(rnd);
    gaps = idx.take(widget.t == 3 ? 2 : 1).toList()..sort();
    filled.clear();
    busy = false;
    _choices();
    if (mounted) setState(() {});
    TtsService.I.speak(tr('missingQ'));
  }

  void _choices() {
    final g = gap;
    if (g != null) choices = pickWithAnswer(pool, seq[g], 3);
  }

  Future<void> _right(String v) async {
    setState(() => filled[gap!] = v);
    TtsService.I.speak(v, lang: 'en');
    if (gap != null) {
      setState(_choices);
      return;
    }
    busy = true;
    if (!await rewardCorrect(context, _layer)) return;
    await Future.delayed(const Duration(milliseconds: 1600));
    if (mounted) _round();
  }

  @override
  Widget build(BuildContext context) {
    final row = FittedBox(
      child: Row(children: [
        for (var i = 0; i < seq.length; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            margin: const EdgeInsets.all(6),
            width: 96,
            height: 110,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: gaps.contains(i)
                  ? (filled[i] != null ? AppColors.green : Colors.white)
                  : AppColors.bubbles[i % AppColors.bubbles.length],
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: i == gap ? AppColors.purple : Colors.white, width: i == gap ? 6 : 4),
              boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 6, offset: Offset(0, 4))],
            ),
            child: Text(
              gaps.contains(i) ? (filled[i] ?? '?') : seq[i],
              style: kidText(54, color: gaps.contains(i) && filled[i] == null ? AppColors.purple : Colors.white),
            ),
          ),
      ]),
    );
    return GameScaffold(
      emoji: '❓',
      title: tr('missing'),
      color: AppColors.orange,
      onRepeat: () => TtsService.I.speak(tr('missingQ')),
      body: CelebrationLayer(
        key: _layer,
        game: 'missing',
        level: widget.level,
        child: Column(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          Padding(padding: const EdgeInsets.all(12), child: row),
          ChoiceBubbles(
            key: ValueKey('${seq.join()}-$gap'),
            options: choices,
            correct: gap == null ? '' : seq[gap!],
            enabled: !busy,
            onCorrect: _right,
            onWrong: () => gentleTryAgain(_layer),
          ),
        ]),
      ),
    );
  }
}
