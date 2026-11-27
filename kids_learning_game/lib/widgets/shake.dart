import 'dart:math';

import 'package:flutter/material.dart';

/// Gently wiggles its child every time [trigger] changes (used for "try again").
class Shake extends StatelessWidget {
  const Shake({super.key, required this.trigger, required this.child});
  final int trigger;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (trigger == 0) return child;
    return TweenAnimationBuilder<double>(
      key: ValueKey(trigger),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 450),
      builder: (_, v, c) => Transform.translate(
        offset: Offset(sin(v * pi * 6) * 10 * (1 - v), 0),
        child: c,
      ),
      child: child,
    );
  }
}
