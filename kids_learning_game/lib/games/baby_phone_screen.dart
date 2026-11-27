import 'package:flutter/material.dart';

import '../services/sound_service.dart';
import '../services/strings.dart';
import '../services/tts_service.dart';
import '../widgets/app_theme.dart';
import '../widgets/bouncy_button.dart';
import '../widgets/game_scaffold.dart';

/// Toy phone: press numbers to hear and see them, animal buttons make sounds,
/// the green button "calls". No real calls, no internet.
class BabyPhoneScreen extends StatefulWidget {
  const BabyPhoneScreen({super.key});
  @override
  State<BabyPhoneScreen> createState() => _BabyPhoneScreenState();
}

class _BabyPhoneScreenState extends State<BabyPhoneScreen> {
  static const animals = [
    ('🐮', 'The cow says moo!'),
    ('🐶', 'The dog says woof woof!'),
    ('🐱', 'The cat says meow!'),
    ('🦁', 'The lion says roar!'),
    ('🐔', 'The hen says cluck cluck!'),
    ('🐸', 'The frog says ribbit!'),
  ];
  static const keyEmoji = ['🍩', '🍎', '🐤', '🌸', '⭐', '🐟', '🍓', '🎈', '🚗', '🍌'];

  String screen = '📞';
  String sub = '';

  void _num(int n) {
    SoundService.I.pop();
    setState(() {
      screen = '$n';
      sub = n == 0 ? '' : keyEmoji[n] * n;
    });
    TtsService.I.speak('$n');
  }

  void _animal(int i) {
    setState(() {
      screen = animals[i].$1;
      sub = '';
    });
    TtsService.I.speak(animals[i].$2, lang: 'en');
  }

  void _call() {
    setState(() {
      screen = '☎️';
      sub = '👋';
    });
    TtsService.I.speak(tr('phoneHello'));
  }

  @override
  Widget build(BuildContext context) {
    final keys = [1, 2, 3, 4, 5, 6, 7, 8, 9, -1, 0, -2];
    final phone = Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFFFF8BD0), Color(0xFF9B5DE5)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(48),
        border: Border.all(color: Colors.white, width: 6),
        boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 18, offset: Offset(0, 10))],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 280,
          height: 130,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFFB8F2FF), Color(0xFFE8FBFF)]),
            borderRadius: BorderRadius.circular(28),
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: Text(screen, key: ValueKey(screen), style: kidText(64, color: AppColors.navy)),
            ),
            if (sub.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: FittedBox(child: Text(sub, style: const TextStyle(fontSize: 24))),
              ),
          ]),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: 280,
          child: Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 10, children: [
            for (final k in keys)
              BouncyButton(
                width: 80,
                height: 72,
                minSize: 64,
                radius: 24,
                padding: EdgeInsets.zero,
                color: k >= 0 ? AppColors.bubbles[k % 6] : (k == -1 ? AppColors.green : AppColors.red),
                onTap: () {
                  if (k >= 0) {
                    _num(k);
                  } else if (k == -1) {
                    _call();
                  } else {
                    setState(() {
                      screen = '📞';
                      sub = '';
                    });
                    TtsService.I.stop();
                  }
                },
                child: k >= 0
                    ? Text('$k', style: kidText(38, color: Colors.white))
                    : Icon(k == -1 ? Icons.call_rounded : Icons.call_end_rounded, size: 40, color: Colors.white),
              ),
          ]),
        ),
      ]),
    );
    final animalBar = Wrap(
      alignment: WrapAlignment.center,
      spacing: 10,
      runSpacing: 10,
      children: [
        for (var i = 0; i < animals.length; i++)
          BouncyButton(
            color: Colors.white,
            padding: const EdgeInsets.all(6),
            onTap: () => _animal(i),
            child: Text(animals[i].$1, style: const TextStyle(fontSize: 46)),
          ),
      ],
    );
    return GameScaffold(
      emoji: '📱',
      title: tr('phone'),
      color: AppColors.pink,
      body: LayoutBuilder(builder: (context, c) {
        final landscape = c.maxWidth > c.maxHeight;
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: landscape
                ? Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    phone,
                    const SizedBox(width: 24),
                    SizedBox(width: 280, child: animalBar),
                  ])
                : Column(children: [phone, const SizedBox(height: 20), animalBar]),
          ),
        );
      }),
    );
  }
}
