import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'bouncy_button.dart';
import 'shake.dart';

/// Big round text choices (letters, numbers). Wrong taps wiggle gently.
class ChoiceBubbles extends StatefulWidget {
  const ChoiceBubbles({
    super.key,
    required this.options,
    required this.correct,
    required this.onCorrect,
    required this.onWrong,
    this.enabled = true,
    this.vertical = false,
    this.size = 100,
  });

  final List<String> options;
  final String correct;
  final ValueChanged<String> onCorrect;
  final VoidCallback onWrong;
  final bool enabled;
  final bool vertical;
  final double size;

  @override
  State<ChoiceBubbles> createState() => _ChoiceBubblesState();
}

class _ChoiceBubblesState extends State<ChoiceBubbles> {
  final Map<String, int> _shake = {};

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      for (var i = 0; i < widget.options.length; i++)
        Padding(
          padding: const EdgeInsets.all(8),
          child: Shake(
            trigger: _shake[widget.options[i]] ?? 0,
            child: BouncyButton(
              width: widget.size,
              height: widget.size,
              radius: widget.size,
              padding: const EdgeInsets.all(8),
              color: AppColors.bubbles[i % AppColors.bubbles.length],
              onTap: () {
                if (!widget.enabled) return;
                final v = widget.options[i];
                if (v == widget.correct) {
                  widget.onCorrect(v);
                } else {
                  setState(() => _shake[v] = (_shake[v] ?? 0) + 1);
                  widget.onWrong();
                }
              },
              child: FittedBox(
                child: Text(widget.options[i],
                    style: kidText(widget.size * 0.5, color: Colors.white)),
              ),
            ),
          ),
        ),
    ];
    return Wrap(
      direction: widget.vertical ? Axis.vertical : Axis.horizontal,
      alignment: WrapAlignment.center,
      runAlignment: WrapAlignment.center,
      children: children,
    );
  }
}
