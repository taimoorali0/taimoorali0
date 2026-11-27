import 'package:flutter/material.dart';

import '../../services/gallery_service.dart';
import '../../services/strings.dart';
import '../../services/tts_service.dart';
import '../../widgets/app_theme.dart';
import '../../widgets/game_scaffold.dart';
import 'palette.dart';

class Stroke {
  Stroke(this.color, this.width);
  final Color color;
  final double width;
  final List<Offset> points = []; // normalised 0..1 so rotation keeps drawing
}

class DrawingController extends ChangeNotifier {
  final List<Stroke> strokes = [];
  void start(Stroke s, Offset p) {
    strokes.add(s..points.add(p));
    notifyListeners();
  }

  void add(Offset p) {
    if (strokes.isEmpty) return;
    strokes.last.points.add(p);
    notifyListeners();
  }

  void undo() {
    if (strokes.isNotEmpty) strokes.removeLast();
    notifyListeners();
  }

  void clear() {
    strokes.clear();
    notifyListeners();
  }
}

/// Free finger painting with 12 colours, 3 brush sizes, eraser, undo, clear, save.
class FreeDrawScreen extends StatefulWidget {
  const FreeDrawScreen({super.key});
  @override
  State<FreeDrawScreen> createState() => _FreeDrawScreenState();
}

class _FreeDrawScreenState extends State<FreeDrawScreen> {
  static const canvasColor = Colors.white;
  final _ctrl = DrawingController();
  final _boundary = GlobalKey();
  Color color = paintColors.first;
  double brush = 14;
  bool eraser = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final ok = await GalleryService.saveBoundary(_boundary);
    if (!mounted) return;
    final msg = ok ? tr('saved') : tr('saveFail');
    TtsService.I.speak(msg);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg, style: kidText(22, color: Colors.white))));
  }

  Widget _brushIcon(double size) => Container(
        width: size + 6,
        height: size + 6,
        decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle),
      );

  List<Widget> _tools() => [
        for (final s in [6.0, 14.0, 28.0])
          ToolButton(
            active: !eraser && brush == s,
            onTap: () => setState(() {
              brush = s;
              eraser = false;
            }),
            icon: _brushIcon(s),
          ),
        ToolButton(
          active: eraser,
          color: AppColors.pink,
          onTap: () => setState(() => eraser = true),
          icon: const Text('🧽', style: TextStyle(fontSize: 38)),
        ),
        ToolButton(
          color: AppColors.orange,
          onTap: _ctrl.undo,
          icon: const Icon(Icons.undo_rounded, size: 44, color: Colors.white),
        ),
        ToolButton(
          color: AppColors.red,
          onTap: _ctrl.clear,
          icon: const Icon(Icons.delete_rounded, size: 44, color: Colors.white),
        ),
        ToolButton(
          color: AppColors.green,
          onTap: _save,
          icon: const Icon(Icons.save_alt_rounded, size: 44, color: Colors.white),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      emoji: '🖌️',
      color: AppColors.purple,
      onRepeat: () => TtsService.I.speak(tr('paintQ')),
      body: LayoutBuilder(builder: (context, c) {
        final landscape = c.maxWidth > c.maxHeight;
        final canvas = Padding(
          padding: const EdgeInsets.all(8),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: RepaintBoundary(
              key: _boundary,
              child: LayoutBuilder(builder: (context, cc) {
                final size = Size(cc.maxWidth, cc.maxHeight);
                Offset norm(Offset p) => Offset(p.dx / size.width, p.dy / size.height);
                return GestureDetector(
                  onPanStart: (d) => _ctrl.start(
                      Stroke(eraser ? canvasColor : color, eraser ? 36 : brush),
                      norm(d.localPosition)),
                  onPanUpdate: (d) => _ctrl.add(norm(d.localPosition)),
                  child: CustomPaint(
                    size: size,
                    painter: _DrawPainter(_ctrl, canvasColor),
                  ),
                );
              }),
            ),
          ),
        );
        final palette = ColorPalette(
          selected: eraser ? null : color,
          axis: landscape ? Axis.vertical : Axis.horizontal,
          onPick: (col) => setState(() {
            color = col;
            eraser = false;
          }),
        );
        if (landscape) {
          return Row(children: [
            SizedBox(width: 84, child: palette),
            Expanded(child: canvas),
            SizedBox(width: 96, child: SingleChildScrollView(child: Column(children: _tools()))),
          ]);
        }
        return Column(children: [
          Expanded(child: canvas),
          SizedBox(height: 80, child: palette),
          SizedBox(
            height: 94,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: _tools()),
            ),
          ),
        ]);
      }),
    );
  }
}

class _DrawPainter extends CustomPainter {
  _DrawPainter(this.ctrl, this.bg) : super(repaint: ctrl);
  final DrawingController ctrl;
  final Color bg;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = bg);
    for (final s in ctrl.strokes) {
      final paint = Paint()
        ..color = s.color
        ..strokeWidth = s.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      final pts = [for (final p in s.points) Offset(p.dx * size.width, p.dy * size.height)];
      if (pts.length == 1) {
        canvas.drawCircle(pts.first, s.width / 2, paint..style = PaintingStyle.fill);
        continue;
      }
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (final p in pts.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DrawPainter old) => false;
}
