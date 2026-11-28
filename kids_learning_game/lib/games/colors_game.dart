import 'dart:math';

import 'package:flutter/material.dart';

import '../services/game_utils.dart';
import '../services/storage_service.dart';
import '../services/strings.dart';
import '../services/tts_service.dart';
import '../widgets/app_theme.dart';
import '../widgets/celebration_layer.dart';
import '../widgets/game_scaffold.dart';
import '../widgets/shake.dart';

/// Toddler game (ages 1-4): learn colours, then shapes.
/// Tier 1: 2 colour blobs, Tier 2: 3-4 colours, Tier 3: colour + shape.
class ColorsGame extends StatefulWidget {
  const ColorsGame({super.key, required this.level});
  final int level;

  /// Difficulty tier 1-3 (levels 1-3, 4-6, 7-9).
  int get t => (level + 2) ~/ 3;

  @override
  State<ColorsGame> createState() => _ColorsGameState();
}

class _ColorInfo {
  const _ColorInfo(this.color, this.en, this.ur);
  final Color color;
  final String en, ur;
  String get name => AppState.I.isUrdu ? ur : en;
}

const _colors = [
  _ColorInfo(Color(0xFFE53935), 'red', 'لال'),
  _ColorInfo(Color(0xFF1E88E5), 'blue', 'نیلا'),
  _ColorInfo(Color(0xFF43A047), 'green', 'ہرا'),
  _ColorInfo(Color(0xFFFDD835), 'yellow', 'پیلا'),
  _ColorInfo(Color(0xFFFB8C00), 'orange', 'نارنجی'),
  _ColorInfo(Color(0xFF8E24AA), 'purple', 'جامنی'),
  _ColorInfo(Color(0xFFEC407A), 'pink', 'گلابی'),
  _ColorInfo(Color(0xFF6D4C41), 'brown', 'بھورا'),
];

enum Shape { circle, square, triangle, star, heart }

const _shapeNames = {
  Shape.circle: ('circle', 'دائرہ'),
  Shape.square: ('square', 'چوکور'),
  Shape.triangle: ('triangle', 'تکون'),
  Shape.star: ('star', 'ستارہ'),
  Shape.heart: ('heart', 'دل'),
};

class _Item {
  _Item(this.color, this.shape);
  final _ColorInfo color;
  final Shape shape;
}

class _ColorsGameState extends State<ColorsGame> {
  final _layer = GlobalKey<CelebrationLayerState>();
  late List<_Item> items;
  late _Item answer;
  final Map<int, int> _shake = {};
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _next();
  }

  void _next() {
    final n = const [2, 3, 4][widget.t - 1] + (widget.level - 1) % 3 ~/ 2;
    final cols = (List.of(_colors)..shuffle(rnd)).take(n).toList();
    if (widget.t < 3) {
      items = [for (final c in cols) _Item(c, Shape.circle)];
    } else {
      final shapes = List.of(Shape.values)..shuffle(rnd);
      items = [for (var i = 0; i < n; i++) _Item(cols[i], shapes[i % shapes.length])];
    }
    answer = items[rnd.nextInt(items.length)];
    _shake.clear();
    busy = false;
    if (mounted) setState(() {});
    _speak();
  }

  String get question {
    if (widget.t < 3) return tr('colorQ', {'c': answer.color.name});
    final s = _shapeNames[answer.shape]!;
    return tr('shapeQ', {'c': answer.color.name, 's': AppState.I.isUrdu ? s.$2 : s.$1});
  }

  void _speak() => TtsService.I.speak(question);

  Future<void> _tap(int i) async {
    if (busy) return;
    if (items[i] != answer) {
      setState(() => _shake[i] = (_shake[i] ?? 0) + 1);
      gentleTryAgain(_layer);
      return;
    }
    busy = true;
    if (!await rewardCorrect(context, _layer)) return;
    await Future.delayed(const Duration(milliseconds: 1300));
    if (mounted) _next();
  }

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      emoji: '🌈',
      title: tr('colors'),
      color: AppColors.pink,
      onRepeat: _speak,
      body: CelebrationLayer(
        key: _layer,
        game: 'colors',
        level: widget.level,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Text('🔊 ', style: TextStyle(fontSize: 28)),
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: answer.color.color, shape: BoxShape.circle),
                ),
              ]),
            ),
          ),
          Expanded(
            child: LayoutBuilder(builder: (context, c) {
              final n = items.length;
              final landscape = c.maxWidth > c.maxHeight;
              final cols = landscape ? n : (n <= 2 ? 1 : 2);
              final rows = (n / cols).ceil();
              final size = min(min(c.maxWidth / cols, c.maxHeight / rows) * 0.8, 220.0);
              return Center(
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 20,
                  runSpacing: 20,
                  children: [
                    for (var i = 0; i < n; i++)
                      GestureDetector(
                        onTap: () => _tap(i),
                        child: Shake(
                          trigger: _shake[i] ?? 0,
                          child: TweenAnimationBuilder<double>(
                            key: ValueKey('${items[i].color.en}${items[i].shape}'),
                            tween: Tween(begin: 0, end: 1),
                            duration: Duration(milliseconds: 400 + i * 120),
                            curve: Curves.elasticOut,
                            builder: (_, v, child) => Transform.scale(scale: v, child: child),
                            child: CustomPaint(
                              size: Size.square(size),
                              painter: ShapePainter(items[i].shape, items[i].color.color),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            }),
          ),
        ]),
      ),
    );
  }
}

/// Draws a friendly, glossy shape.
class ShapePainter extends CustomPainter {
  ShapePainter(this.shape, this.color);
  final Shape shape;
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final c = Offset(w / 2, h / 2);
    final r = min(w, h) * 0.45;
    Path p;
    switch (shape) {
      case Shape.circle:
        p = Path()..addOval(Rect.fromCircle(center: c, radius: r));
      case Shape.square:
        p = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromCircle(center: c, radius: r * 0.85), Radius.circular(r * 0.2)));
      case Shape.triangle:
        p = Path()
          ..moveTo(c.dx, c.dy - r)
          ..lineTo(c.dx + r, c.dy + r * 0.8)
          ..lineTo(c.dx - r, c.dy + r * 0.8)
          ..close();
      case Shape.star:
        p = Path();
        for (var i = 0; i < 10; i++) {
          final a = -pi / 2 + i * pi / 5;
          final rr = i.isEven ? r : r * 0.45;
          final pt = c + Offset(cos(a) * rr, sin(a) * rr);
          i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
        }
        p.close();
      case Shape.heart:
        p = Path()
          ..moveTo(c.dx, c.dy + r * 0.85)
          ..cubicTo(c.dx - r * 1.4, c.dy - r * 0.1, c.dx - r * 0.6, c.dy - r * 1.1, c.dx, c.dy - r * 0.4)
          ..cubicTo(c.dx + r * 0.6, c.dy - r * 1.1, c.dx + r * 1.4, c.dy - r * 0.1, c.dx, c.dy + r * 0.85)
          ..close();
    }
    canvas.drawShadow(p, Colors.black, 6, false);
    canvas.drawPath(
        p,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.35, -0.45),
            colors: [Color.lerp(color, Colors.white, 0.45)!, color, AppColors.darker(color, 0.15)],
            stops: const [0, 0.6, 1],
          ).createShader(Offset.zero & s));
    canvas.drawPath(
        p,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5);
  }

  @override
  bool shouldRepaint(covariant ShapePainter old) => old.shape != shape || old.color != color;
}
