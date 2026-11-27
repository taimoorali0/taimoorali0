import 'package:flutter/material.dart';

import '../services/storage_service.dart';
import 'app_theme.dart';

/// Shows the total stars collected; updates live.
class StarsBadge extends StatelessWidget {
  const StarsBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (_, __) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.yellow,
          borderRadius: BorderRadius.circular(40),
          border: Border.all(color: Colors.white, width: 4),
          boxShadow: [BoxShadow(color: AppColors.darker(AppColors.yellow), offset: const Offset(0, 4))],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Text('⭐', style: TextStyle(fontSize: 30)),
          const SizedBox(width: 6),
          Text('${AppState.I.stars}', style: kidText(30)),
        ]),
      ),
    );
  }
}
