import 'dart:math';

import 'package:flutter/material.dart';

/// "Bobo" the friendly bear mascot, drawn with Flutter shapes.
/// ASSET SWAP: replace the CustomPaint with Image.asset('assets/images/mascot.png').
class Mascot extends StatefulWidget {
  const Mascot({super.key, this.size = 120, this.bounce = true});
  final double size;
  final bool bounce;

  @override
  State<Mascot> createState() => _MascotState();
}

class _MascotState extends State<Mascot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void initState() {
    super.initState();
    if (widget.bounce) _c.repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final paint = CustomPaint(
        size: Size.square(widget.size), painter: _BearPainter());
    if (!widget.bounce) return paint;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) => Transform.translate(
        offset: Offset(0, -widget.size * 0.06 * Curves.easeInOut.transform(_c.value)),
        child: Transform.rotate(angle: (_c.value - 0.5) * 0.08, child: child),
      ),
      child: paint,
    );
  }
}

class _BearPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100;
    canvas.scale(s);
    final brown = Paint()..color = const Color(0xFFC68B59);
    final light = Paint()..color = const Color(0xFFF3D2A8);
    final dark = Paint()..color = const Color(0xFF3D2B1F);
    final pink = Paint()..color = const Color(0xFFFF9AA2);
    final outline = Paint()
      ..color = const Color(0xFF7A4E2D)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;

    // Ears
    for (final x in [22.0, 78.0]) {
      canvas.drawCircle(Offset(x, 22), 14, brown);
      canvas.drawCircle(Offset(x, 22), 14, outline);
      canvas.drawCircle(Offset(x, 22), 7, light);
    }
    // Head
    canvas.drawCircle(const Offset(50, 54), 40, brown);
    canvas.drawCircle(const Offset(50, 54), 40, outline);
    // Muzzle
    canvas.drawOval(Rect.fromCenter(center: const Offset(50, 68), width: 40, height: 30), light);
    // Eyes
    canvas.drawCircle(const Offset(36, 48), 6, dark);
    canvas.drawCircle(const Offset(64, 48), 6, dark);
    canvas.drawCircle(const Offset(38, 46), 2, Paint()..color = Colors.white);
    canvas.drawCircle(const Offset(66, 46), 2, Paint()..color = Colors.white);
    // Cheeks
    canvas.drawCircle(const Offset(26, 62), 6, pink);
    canvas.drawCircle(const Offset(74, 62), 6, pink);
    // Nose
    canvas.drawOval(Rect.fromCenter(center: const Offset(50, 61), width: 14, height: 9), dark);
    // Smile
    final smile = Paint()
      ..color = const Color(0xFF3D2B1F)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCenter(center: const Offset(50, 68), width: 18, height: 14),
        0.2, pi - 0.4, false, smile);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
