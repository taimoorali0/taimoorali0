import 'package:flutter/material.dart';

import '../../widgets/app_theme.dart';
import '../../widgets/bouncy_button.dart';

/// The 12 painting colours.
const List<Color> paintColors = [
  Color(0xFFE53935), // red
  Color(0xFFFF9800), // orange
  Color(0xFFFFEB3B), // yellow
  Color(0xFF8BC34A), // light green
  Color(0xFF2E7D32), // green
  Color(0xFF00BCD4), // teal
  Color(0xFF64B5F6), // light blue
  Color(0xFF1E40AF), // blue
  Color(0xFF8E24AA), // purple
  Color(0xFFF06292), // pink
  Color(0xFF795548), // brown
  Color(0xFF212121), // black
];

/// Scrollable row/column of colour swatches.
class ColorPalette extends StatelessWidget {
  const ColorPalette({
    super.key,
    required this.selected,
    required this.onPick,
    this.axis = Axis.horizontal,
  });

  final Color? selected;
  final ValueChanged<Color> onPick;
  final Axis axis;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: axis,
      padding: const EdgeInsets.all(6),
      child: Flex(direction: axis, children: [
        for (final c in paintColors)
          GestureDetector(
            onTap: () => onPick(c),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              margin: const EdgeInsets.all(5),
              width: selected == c ? 66 : 56,
              height: selected == c ? 66 : 56,
              decoration: BoxDecoration(
                color: c,
                shape: BoxShape.circle,
                border: Border.all(
                    color: selected == c ? AppColors.dark : Colors.white,
                    width: selected == c ? 5 : 3),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Small square tool button (undo, clear, save...).
class ToolButton extends StatelessWidget {
  const ToolButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.color = AppColors.blue,
    this.active = false,
  });
  final Widget icon;
  final VoidCallback onTap;
  final Color color;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(5),
      child: BouncyButton(
        minSize: 72,
        width: 80,
        height: 80,
        radius: 22,
        padding: const EdgeInsets.all(4),
        color: active ? AppColors.yellow : color,
        onTap: onTap,
        child: icon,
      ),
    );
  }
}
