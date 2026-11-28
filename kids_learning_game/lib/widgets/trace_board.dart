import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'app_theme.dart';

/// Something the child traces with a finger: a letter, number or line.
abstract class TraceShape {
  /// Draws the faint guide the child follows.
  void paintGuide(Canvas canvas, Size size);

  /// Points (0..1 coordinates) the finger should pass over.
  Future<List<Offset>> targetPoints();

  /// Brush thickness as a fraction of the board side.
  double get brush;
}

/// Trace a character such as "A", "a" or "7".
class GlyphShape extends TraceShape {
  GlyphShape(this.text);
  final String text;

  @override
  double get brush => 0.085;

  TextPainter _tp(double side, Paint paint) => TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: 'Fredoka',
            fontVariations: const [FontVariation('wght', 600)],
            fontSize: side * (text.length > 1 ? 0.62 : 0.8),
            height: 1.0,
            foreground: paint,
          ),
        ),
      )..layout();

  void _draw(Canvas c, Size s, Paint paint) {
    final side = min(s.width, s.height);
    final tp = _tp(side, paint);
    tp.paint(c, Offset((s.width - tp.width) / 2, (s.height - tp.height) / 2));
  }

  @override
  void paintGuide(Canvas canvas, Size size) {
    _draw(canvas, size, Paint()..color = const Color(0xFFEDE9FF));
    _draw(
      canvas,
      size,
      Paint()
        ..color = const Color(0xFFB9A8F5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.012,
    );
  }

  @override
  Future<List<Offset>> targetPoints() async {
    const n = 160;
    final rec = ui.PictureRecorder();
    _draw(Canvas(rec), const Size(n * 1.0, n * 1.0), Paint()..color = Colors.black);
    final img = await rec.endRecording().toImage(n, n);
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    final pts = <Offset>[];
    if (data == null) return pts;
    for (var y = 0; y < n; y += 5) {
      for (var x = 0; x < n; x += 5) {
        if (data.getUint8((y * n + x) * 4 + 3) > 128) pts.add(Offset(x / n, y / n));
      }
    }
    return pts;
  }
}

/// Trace a path drawn in a 100x100 box, from start (ladybug) to end (flower).
class PathShape extends TraceShape {
  PathShape(this.path);
  final Path path;

  @override
  double get brush => 0.075;

  @override
  void paintGuide(Canvas canvas, Size size) {
    final s = size.width / 100;
    canvas.save();
    canvas.scale(s);
    canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFFEDE9FF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
    final dot = Paint()..color = const Color(0xFFB9A8F5);
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 4) {
        canvas.drawCircle(m.getTangentForOffset(d)!.position, 1.1, dot);
      }
    }
    canvas.restore();
    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final start = metrics.first.getTangentForOffset(0)!.position * s;
    final end = metrics.last.getTangentForOffset(metrics.last.length)!.position * s;
    _emoji(canvas, '🐞', start, size.width * 0.09);
    _emoji(canvas, '🌸', end, size.width * 0.09);
  }

  void _emoji(Canvas c, String e, Offset at, double fs) {
    final tp = TextPainter(
        text: TextSpan(text: e, style: TextStyle(fontSize: fs)),
        textDirection: TextDirection.ltr)
      ..layout();
    tp.paint(c, at - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  Future<List<Offset>> targetPoints() async {
    final pts = <Offset>[];
    for (final m in path.computeMetrics()) {
      for (double d = 0; d <= m.length; d += 2.5) {
        pts.add(m.getTangentForOffset(d)!.position / 100);
      }
    }
    return pts;
  }
}

/// Square board where the child traces [shape]. Calls [onDone] once enough
/// of the shape is covered (and the child mostly stayed on it).
class TraceBoard extends StatefulWidget {
  const TraceBoard({
    super.key,
    required this.shape,
    required this.onDone,
    this.onMiss,
    this.ink = AppColors.purple,
  });

  /// Called when a whole stroke went far off the shape (costs a heart).
  final VoidCallback? onMiss;

  final TraceShape shape;
  final VoidCallback onDone;
  final Color ink;

  @override
  State<TraceBoard> createState() => TraceBoardState();
}

class TraceBoardState extends State<TraceBoard> {
  List<Offset> _targets = [];
  List<bool> _covered = [];
  final List<List<Offset>> _strokes = [];
  int _onPts = 0, _allPts = 0, _strokeOn = 0, _strokeAll = 0;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant TraceBoard old) {
    super.didUpdateWidget(old);
    if (old.shape != widget.shape) _load();
  }

  Future<void> _load() async {
    final shape = widget.shape;
    reset();
    final t = await shape.targetPoints();
    if (!mounted || shape != widget.shape) return;
    setState(() {
      _targets = t;
      _covered = List.filled(t.length, false);
    });
  }

  void reset() {
    setState(() {
      _strokes.clear();
      _covered = List.filled(_targets.length, false);
      _onPts = 0;
      _allPts = 0;
      _done = false;
    });
  }

  void _add(Offset p) {
    final r = widget.shape.brush * 0.9;
    var near = false;
    for (var i = 0; i < _targets.length; i++) {
      final d = (_targets[i] - p).distance;
      if (d < r * 1.6) near = true;
      if (!_covered[i] && d < r) _covered[i] = true;
    }
    _allPts++;
    _strokeAll++;
    if (near) {
      _onPts++;
      _strokeOn++;
    }
    _strokes.last.add(p);
    setState(() {});
    if (_done || _targets.isEmpty) return;
    final frac = _covered.where((c) => c).length / _targets.length;
    if (frac >= 0.85 && _onPts >= _allPts * 0.6) {
      _done = true;
      widget.onDone();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(36),
          border: Border.all(color: Colors.white, width: 6),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 16, offset: Offset(0, 8))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(30),
          child: LayoutBuilder(builder: (context, c) {
            final side = c.maxWidth;
            return GestureDetector(
              onPanEnd: (_) {
                if (!_done && _strokeAll > 14 && _strokeOn < _strokeAll * 0.4) {
                  setState(() => _strokes.removeLast());
                  widget.onMiss?.call();
                }
              },
              onPanStart: (d) {
                _strokeOn = 0;
                _strokeAll = 0;
                _strokes.add([]);
                _add(d.localPosition / side);
              },
              onPanUpdate: (d) => _add(d.localPosition / side),
              child: CustomPaint(
                size: Size.square(side),
                painter: _TracePainter(widget.shape, _strokes, widget.ink),
              ),
            );
          }),
        ),
      ),
    );
  }
}

class _TracePainter extends CustomPainter {
  _TracePainter(this.shape, this.strokes, this.ink);
  final TraceShape shape;
  final List<List<Offset>> strokes;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    shape.paintGuide(canvas, size);
    final paint = Paint()
      ..shader = LinearGradient(colors: [ink, Color.lerp(ink, AppColors.pink, 0.6)!])
          .createShader(Offset.zero & size)
      ..strokeWidth = size.width * shape.brush
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final s in strokes) {
      if (s.isEmpty) continue;
      final path = Path()..moveTo(s.first.dx * size.width, s.first.dy * size.height);
      for (final p in s) {
        path.lineTo(p.dx * size.width, p.dy * size.height);
      }
      if (s.length == 1) path.lineTo(s.first.dx * size.width + 0.1, s.first.dy * size.height);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
