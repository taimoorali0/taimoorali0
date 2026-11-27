import 'package:flutter/material.dart';

import 'app_theme.dart';

/// A box of tappable emoji objects. Tapped ones grow and show their count.
class CountGroup extends StatelessWidget {
  const CountGroup({
    super.key,
    required this.emoji,
    required this.start,
    required this.count,
    required this.tapOrder,
    required this.onTapItem,
    this.itemSize = 44,
    this.maxCols = 5,
    this.color = Colors.white,
    this.label,
  });

  final String emoji;
  final int start; // global index of first item
  final int count;
  final Map<int, int> tapOrder; // global index -> number spoken
  final ValueChanged<int> onTapItem;
  final double itemSize;
  final int maxCols;
  final Color color;
  final String? label; // e.g. big number under the group (level 3)

  @override
  Widget build(BuildContext context) {
    final cols = count.clamp(1, maxCols);
    final cell = itemSize + 8;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.darker(color, 0.15), width: 3),
        ),
        child: SizedBox(
          width: cols * cell,
          child: Wrap(children: [
            for (var i = 0; i < count; i++) _item(start + i, cell),
          ]),
        ),
      ),
      if (label != null) Text(label!, style: kidText(itemSize * 0.9)),
    ]);
  }

  Widget _item(int index, double cell) {
    final n = tapOrder[index];
    return GestureDetector(
      onTap: () => onTapItem(index),
      child: SizedBox(
        width: cell,
        height: cell,
        child: Stack(alignment: Alignment.center, children: [
          AnimatedScale(
            scale: n != null ? 1.15 : 1,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutBack,
            child: Text(emoji, style: TextStyle(fontSize: itemSize * 0.8)),
          ),
          if (n != null)
            Positioned(
              right: 0,
              top: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                    color: AppColors.purple, borderRadius: BorderRadius.circular(10)),
                child: Text('$n', style: kidText(itemSize * 0.32, color: Colors.white)),
              ),
            ),
        ]),
      ),
    );
  }
}
