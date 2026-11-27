import 'package:flutter/material.dart';

import '../../services/strings.dart';
import '../../services/tts_service.dart';
import '../../widgets/app_theme.dart';
import '../../widgets/bouncy_button.dart';
import '../../widgets/game_scaffold.dart';
import 'color_fill_screen.dart';
import 'free_draw_screen.dart';
import 'outlines.dart';

/// Game 5: choose free draw or one of the colour-fill pictures.
/// (Painting is creative play, so it has no levels.)
class PaintingMenu extends StatefulWidget {
  const PaintingMenu({super.key});
  @override
  State<PaintingMenu> createState() => _PaintingMenuState();
}

class _PaintingMenuState extends State<PaintingMenu> {
  final outlines = buildOutlines();

  @override
  void initState() {
    super.initState();
    TtsService.I.speak(tr('paintQ'));
  }

  void _go(Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      emoji: '🎨',
      title: tr('painting'),
      color: AppColors.purple,
      onRepeat: () => TtsService.I.speak(tr('paintQ')),
      body: GridView.extent(
        padding: const EdgeInsets.all(16),
        maxCrossAxisExtent: 200,
        mainAxisSpacing: 16,
        crossAxisSpacing: 16,
        children: [
          BouncyButton(
            color: AppColors.pink,
            onTap: () {
              TtsService.I.speak(tr('freeDraw'));
              _go(const FreeDrawScreen());
            },
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Expanded(child: FittedBox(child: Text('🖌️', style: TextStyle(fontSize: 80)))),
              FittedBox(child: Text(tr('freeDraw'), style: kidText(24, color: Colors.white))),
            ]),
          ),
          for (final o in outlines)
            BouncyButton(
              color: Colors.white,
              padding: const EdgeInsets.all(10),
              onTap: () {
                TtsService.I.speak(o.name.toLowerCase(), lang: 'en');
                _go(ColorFillScreen(picture: o));
              },
              child: AspectRatio(
                aspectRatio: 1,
                child: CustomPaint(painter: OutlinePainter(o, const [])),
              ),
            ),
        ],
      ),
    );
  }
}
