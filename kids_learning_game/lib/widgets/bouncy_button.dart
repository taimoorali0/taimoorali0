import 'package:flutter/material.dart';

import 'app_theme.dart';

/// Big, chunky cartoon button that squishes when pressed.
class BouncyButton extends StatefulWidget {
  const BouncyButton({
    super.key,
    required this.child,
    this.onTap,
    this.color = AppColors.blue,
    this.minSize = 80,
    this.radius = 28,
    this.padding = const EdgeInsets.all(12),
    this.width,
    this.height,
  });

  final Widget child;
  final VoidCallback? onTap;
  final Color color;
  final double minSize;
  final double radius;
  final EdgeInsets padding;
  final double? width;
  final double? height;

  @override
  State<BouncyButton> createState() => _BouncyButtonState();
}

class _BouncyButtonState extends State<BouncyButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 110));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _c.forward(),
      onTapCancel: () => _c.reverse(),
      onTapUp: (_) {
        _c.reverse();
        widget.onTap?.call();
      },
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, child) => Transform.scale(
          scale: 1 - 0.08 * _c.value,
          child: Transform.translate(
              offset: Offset(0, 4 * _c.value), child: child),
        ),
        child: Container(
          width: widget.width,
          height: widget.height,
          constraints: BoxConstraints(
              minWidth: widget.minSize, minHeight: widget.minSize),
          padding: widget.padding,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: widget.color,
            borderRadius: BorderRadius.circular(widget.radius),
            border: Border.all(color: Colors.white, width: 4),
            boxShadow: [
              BoxShadow(
                  color: AppColors.darker(widget.color),
                  offset: const Offset(0, 6)),
            ],
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Squish-on-press wrapper without any decoration (used for game cards).
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 110));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => _c.forward(),
      onTapCancel: () => _c.reverse(),
      onTapUp: (_) {
        _c.reverse();
        widget.onTap?.call();
      },
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, child) => Transform.scale(scale: 1 - 0.05 * _c.value, child: child),
        child: widget.child,
      ),
    );
  }
}
