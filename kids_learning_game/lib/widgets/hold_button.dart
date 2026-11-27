import 'package:flutter/material.dart';

import '../services/strings.dart';
import 'app_theme.dart';

/// Parent lock: must be pressed and held for [duration] to fire.
class HoldToOpen extends StatefulWidget {
  const HoldToOpen({
    super.key,
    required this.onComplete,
    required this.child,
    this.duration = const Duration(seconds: 3),
    this.size = 72,
  });

  final VoidCallback onComplete;
  final Widget child;
  final Duration duration;
  final double size;

  @override
  State<HoldToOpen> createState() => _HoldToOpenState();
}

class _HoldToOpenState extends State<HoldToOpen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: widget.duration)
        ..addStatusListener((s) {
          if (s == AnimationStatus.completed) {
            _c.value = 0;
            widget.onComplete();
          }
        });

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _release() {
    if (_c.value < 0.15) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(tr('holdParent'))));
    }
    if (_c.isAnimating) _c.reverse();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _c.forward(),
      onPointerUp: (_) => _release(),
      onPointerCancel: (_) => _release(),
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: Stack(alignment: Alignment.center, children: [
          widget.child,
          AnimatedBuilder(
            animation: _c,
            builder: (_, __) => SizedBox(
              width: widget.size,
              height: widget.size,
              child: CircularProgressIndicator(
                value: _c.value,
                strokeWidth: 6,
                color: AppColors.green,
                backgroundColor: Colors.transparent,
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
