import 'package:flutter/material.dart';

import '../services/game_utils.dart';
import '../services/strings.dart';
import '../services/tts_service.dart';
import '../widgets/app_theme.dart';
import '../widgets/game_scaffold.dart';

/// Tap a letter to see a picture and hear "A is for apple".
class PhonicsScreen extends StatefulWidget {
  const PhonicsScreen({super.key});
  @override
  State<PhonicsScreen> createState() => _PhonicsScreenState();
}

class _PhonicsScreenState extends State<PhonicsScreen> {
  String? open;

  @override
  void initState() {
    super.initState();
    TtsService.I.speak(tr('phonics'));
  }

  void _tap(String l) {
    final w = letterWords[l]!;
    setState(() => open = l);
    TtsService.I.speakAll([
      (l, 'en'),
      ('$l is for ${w.$1}', 'en'),
      (w.$1, 'en'),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      emoji: '📣',
      title: tr('phonics'),
      color: AppColors.purple,
      body: Stack(children: [
        GridView.extent(
          padding: const EdgeInsets.all(16),
          maxCrossAxisExtent: 120,
          mainAxisSpacing: 14,
          crossAxisSpacing: 14,
          children: [
            for (var i = 0; i < upperAZ.length; i++)
              _LetterTile(
                letter: upperAZ[i],
                color: AppColors.bubbles[i % AppColors.bubbles.length],
                onTap: () => _tap(upperAZ[i]),
              ),
          ],
        ),
        if (open != null)
          Positioned.fill(
            child: GestureDetector(
              onTap: () => setState(() => open = null),
              child: Container(
                color: Colors.black45,
                alignment: Alignment.center,
                child: TweenAnimationBuilder<double>(
                  key: ValueKey(open),
                  tween: Tween(begin: 0.5, end: 1),
                  duration: const Duration(milliseconds: 450),
                  curve: Curves.elasticOut,
                  builder: (_, v, child) => Transform.scale(scale: v, child: child),
                  child: GestureDetector(
                    onTap: () => _tap(open!),
                    child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFFFFF1F9), Color(0xFFEDE7FF)]),
                        borderRadius: BorderRadius.circular(40),
                        border: Border.all(color: Colors.white, width: 6),
                      ),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text('$open${open!.toLowerCase()}', style: kidText(96, color: AppColors.purple)),
                        Text(letterWords[open]!.$2, style: const TextStyle(fontSize: 110)),
                        Text(letterWords[open]!.$1, style: kidText(44, color: AppColors.pink)),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

class _LetterTile extends StatelessWidget {
  const _LetterTile({required this.letter, required this.color, required this.onTap});
  final String letter;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color.lerp(color, Colors.white, 0.25)!, color],
          ),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: Colors.white, width: 4),
          boxShadow: [BoxShadow(color: AppColors.darker(color), offset: const Offset(0, 5))],
        ),
        child: Stack(children: [
          Center(child: FittedBox(child: Text(letter, style: kidText(64, color: Colors.white)))),
          Positioned(
            right: 6,
            bottom: 4,
            child: Text(letterWords[letter]!.$2, style: const TextStyle(fontSize: 22)),
          ),
        ]),
      ),
    );
  }
}
