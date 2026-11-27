import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'bouncy_button.dart';
import 'shake.dart';

/// Three big round number bubbles. Wrong taps wiggle gently.
class AnswerBubbles extends StatefulWidget {
  const AnswerBubbles({
    super.key,
    required this.options,
    required this.correct,
    required this.onCorrect,
    required this.onWrong,
    this.enabled = true,
    this.vertical = false,
  });

  final List<int> options;
  final int correct;
  final VoidCallback onCorrect;
  final VoidCallback onWrong;
  final bool enabled;
  final bool vertical;

  @override
  State<AnswerBubbles> createState() => _AnswerBubblesState();
}

class _AnswerBubblesState extends State<AnswerBubbles> {
  final Map<int, int> _shake = {};

  void _pick(int v) {
    if (!widget.enabled) return;
    if (v == widget.correct) {
      widget.onCorrect();
    } else {
      setState(() => _shake[v] = (_shake[v] ?? 0) + 1);
      widget.onWrong();
    }
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (var i = 0; i < widget.options.length; i++) {
      final v = widget.options[i];
      children.add(Padding(
        padding: const EdgeInsets.all(10),
        child: Shake(
          trigger: _shake[v] ?? 0,
          child: BouncyButton(
            width: 100,
            height: 100,
            radius: 60,
            color: AppColors.bubbles[i % AppColors.bubbles.length],
            onTap: () => _pick(v),
            child: FittedBox(child: Text('$v', style: kidText(48, color: Colors.white))),
          ),
        ),
      ));
    }
    return FittedBox(
      child: widget.vertical
          ? Column(mainAxisSize: MainAxisSize.min, children: children)
          : Row(mainAxisSize: MainAxisSize.min, children: children),
    );
  }
}
