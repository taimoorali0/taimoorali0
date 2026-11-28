import 'dart:math';

import 'package:flutter/material.dart';

/// Bright, friendly background: blue sky, sun, drifting clouds, green hills.
class SkyBackground extends StatefulWidget {
  const SkyBackground({super.key, required this.child});
  final Widget child;

  @override
  State<SkyBackground> createState() => _SkyBackgroundState();
}

class _SkyBackgroundState extends State<SkyBackground> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 40))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      Positioned.fill(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) => CustomPaint(painter: _SkyPainter(_c.value)),
          ),
        ),
      ),
      Positioned.fill(child: widget.child),
    ]);
  }
}

class _SkyPainter extends CustomPainter {
  _SkyPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size s) {
    final rect = Offset.zero & s;
    canvas.drawRect(
        rect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF6CCBFF), Color(0xFFB8E8FF), Color(0xFFE9F9FF)],
          ).createShader(rect));
    // sun
    final sun = Offset(s.width * 0.88, s.height * 0.12);
    canvas.drawCircle(sun, 70, Paint()..color = const Color(0x33FFE066));
    canvas.drawCircle(sun, 48, Paint()..color = const Color(0xFFFFE066));
    // clouds
    final cloud = Paint()..color = Colors.white.withOpacity(0.9);
    for (var i = 0; i < 4; i++) {
      final x = ((t + i * 0.27) % 1.0) * (s.width + 240) - 120;
      final y = s.height * (0.1 + 0.12 * (i % 3));
      final k = 0.7 + 0.15 * (i % 3);
      canvas.drawCircle(Offset(x, y), 26 * k, cloud);
      canvas.drawCircle(Offset(x + 30 * k, y - 12 * k), 32 * k, cloud);
      canvas.drawCircle(Offset(x + 64 * k, y), 26 * k, cloud);
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x - 10 * k, y - 4 * k, 96 * k, 30 * k), Radius.circular(15 * k)),
          cloud);
    }
    // hills
    final back = Path()..moveTo(0, s.height * 0.86);
    for (double x = 0; x <= s.width; x += 10) {
      back.lineTo(x, s.height * 0.84 + sin(x / s.width * pi * 3) * 16);
    }
    back
      ..lineTo(s.width, s.height)
      ..lineTo(0, s.height)
      ..close();
    canvas.drawPath(back, Paint()..color = const Color(0xFF9BE07A));
    final front = Path()..moveTo(0, s.height * 0.92);
    for (double x = 0; x <= s.width; x += 10) {
      front.lineTo(x, s.height * 0.92 + sin(x / s.width * pi * 2 + 1) * 12);
    }
    front
      ..lineTo(s.width, s.height)
      ..lineTo(0, s.height)
      ..close();
    canvas.drawPath(front, Paint()..color = const Color(0xFF6CCB5F));
  }

  @override
  bool shouldRepaint(covariant _SkyPainter old) => old.t != t;
}
