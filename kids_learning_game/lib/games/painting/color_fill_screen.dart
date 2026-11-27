import 'package:flutter/material.dart';

import '../../services/gallery_service.dart';
import '../../services/sound_service.dart';
import '../../services/strings.dart';
import '../../services/tts_service.dart';
import '../../widgets/app_theme.dart';
import '../../widgets/game_scaffold.dart';
import 'outlines.dart';
import 'palette.dart';

/// Tap a region of the outline picture to fill it with the chosen colour.
class ColorFillScreen extends StatefulWidget {
  const ColorFillScreen({super.key, required this.picture});
  final OutlinePicture picture;

  @override
  State<ColorFillScreen> createState() => _ColorFillScreenState();
}

class _ColorFillScreenState extends State<ColorFillScreen> {
  final _boundary = GlobalKey();
  late List<Color?> fills = List.filled(widget.picture.regions.length, null);
  final List<(int, Color?)> history = [];
  Color color = paintColors.first;

  void _tapAt(Offset local, double side) {
    final p = local / side * 100;
    final regions = widget.picture.regions;
    for (var i = regions.length - 1; i >= 0; i--) {
      if (regions[i].contains(p)) {
        if (fills[i] == color) return;
        history.add((i, fills[i]));
        setState(() => fills[i] = color);
        SoundService.I.pop();
        return;
      }
    }
  }

  void _undo() {
    if (history.isEmpty) return;
    final (i, prev) = history.removeLast();
    setState(() => fills[i] = prev);
  }

  void _clear() => setState(() {
        history.clear();
        fills = List.filled(widget.picture.regions.length, null);
      });

  Future<void> _save() async {
    final ok = await GalleryService.saveBoundary(_boundary);
    if (!mounted) return;
    final msg = ok ? tr('saved') : tr('saveFail');
    TtsService.I.speak(msg);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg, style: kidText(22, color: Colors.white))));
  }

  List<Widget> _tools() => [
        ToolButton(color: AppColors.orange, onTap: _undo,
            icon: const Icon(Icons.undo_rounded, size: 44, color: Colors.white)),
        ToolButton(color: AppColors.red, onTap: _clear,
            icon: const Icon(Icons.delete_rounded, size: 44, color: Colors.white)),
        ToolButton(color: AppColors.green, onTap: _save,
            icon: const Icon(Icons.save_alt_rounded, size: 44, color: Colors.white)),
      ];

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      emoji: '🪣',
      color: AppColors.purple,
      onRepeat: () => TtsService.I.speak(tr('paintQ')),
      body: LayoutBuilder(builder: (context, c) {
        final landscape = c.maxWidth > c.maxHeight;
        final picture = Padding(
          padding: const EdgeInsets.all(8),
          child: Center(
            child: AspectRatio(
              aspectRatio: 1,
              child: LayoutBuilder(builder: (context, cc) {
                final side = cc.maxWidth;
                return GestureDetector(
                  onTapUp: (d) => _tapAt(d.localPosition, side),
                  child: RepaintBoundary(
                    key: _boundary,
                    child: CustomPaint(
                      size: Size.square(side),
                      painter: OutlinePainter(widget.picture, fills),
                    ),
                  ),
                );
              }),
            ),
          ),
        );
        final palette = ColorPalette(
          selected: color,
          axis: landscape ? Axis.vertical : Axis.horizontal,
          onPick: (col) => setState(() => color = col),
        );
        if (landscape) {
          return Row(children: [
            SizedBox(width: 84, child: palette),
            Expanded(child: picture),
            SizedBox(width: 96, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: _tools())),
          ]);
        }
        return Column(children: [
          Expanded(child: picture),
          SizedBox(height: 80, child: palette),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: _tools()),
          const SizedBox(height: 8),
        ]);
      }),
    );
  }
}

/// Paints the outline picture; also used for thumbnails.
class OutlinePainter extends CustomPainter {
  OutlinePainter(this.picture, this.fills);
  final OutlinePicture picture;
  final List<Color?> fills;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    canvas.save();
    canvas.scale(size.width / 100);
    final line = Paint()
      ..color = const Color(0xFF222222)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeJoin = StrokeJoin.round;
    for (var i = 0; i < picture.regions.length; i++) {
      final r = picture.regions[i];
      canvas.drawPath(r, Paint()..color = fills.length > i ? (fills[i] ?? Colors.white) : Colors.white);
      canvas.drawPath(r, line);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant OutlinePainter old) => true;
}
