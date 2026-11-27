import 'package:flutter/material.dart';

import '../services/tts_service.dart';
import 'app_theme.dart';
import 'bouncy_button.dart';
import 'stars_badge.dart';

/// Common layout: back button, title emoji, "say it again" speaker, stars.
class GameScaffold extends StatelessWidget {
  const GameScaffold({
    super.key,
    required this.emoji,
    required this.color,
    required this.body,
    this.onRepeat,
    this.title,
  });

  final String emoji;
  final String? title;
  final Color color;
  final Widget body;
  final VoidCallback? onRepeat;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(Colors.white, color, 0.28)!, Color.lerp(Colors.white, color, 0.06)!],
          ),
        ),
        child: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Row(children: [
              BouncyButton(
                minSize: 72,
                color: AppColors.orange,
                padding: const EdgeInsets.all(6),
                onTap: () {
                  TtsService.I.stop();
                  Navigator.maybePop(context);
                },
                child: const Icon(Icons.arrow_back_rounded, size: 44, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Text(emoji, style: const TextStyle(fontSize: 44)),
              if (title != null) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: Text(title!, style: kidText(26), overflow: TextOverflow.ellipsis),
                ),
              ],
              const Spacer(),
              if (onRepeat != null) ...[
                BouncyButton(
                  minSize: 72,
                  color: AppColors.purple,
                  padding: const EdgeInsets.all(6),
                  onTap: onRepeat,
                  child: const Icon(Icons.volume_up_rounded, size: 44, color: Colors.white),
                ),
                const SizedBox(width: 12),
              ],
              const StarsBadge(),
            ]),
          ),
          Expanded(child: body),
        ]),
      ),
      ),
    );
  }
}
