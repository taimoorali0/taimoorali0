import 'package:flutter/material.dart';

import '../services/storage_service.dart';
import '../services/strings.dart';
import '../services/tts_service.dart';
import '../widgets/app_theme.dart';
import '../widgets/bouncy_button.dart';
import '../widgets/game_scaffold.dart';

/// Parent-only settings (opened via 3-second hold on the home screen).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _reset(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('resetConfirm'), style: kidText(24)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('no'), style: kidText(22))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('yes'), style: kidText(22, color: AppColors.red))),
        ],
      ),
    );
    if (ok == true) {
      await AppState.I.resetProgress();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('resetDone'))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        final s = AppState.I;
        return GameScaffold(
          emoji: '⚙️',
          title: tr('settings'),
          color: AppColors.dark,
          body: ListView(padding: const EdgeInsets.all(20), children: [
            Text(tr('language'), style: kidText(26)),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: BouncyButton(
                  color: s.lang == 'en' ? AppColors.blue : Colors.grey,
                  onTap: () {
                    s.setLang('en');
                    TtsService.I.speak('English');
                  },
                  child: Text('🇬🇧 English', style: kidText(26, color: Colors.white)),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: BouncyButton(
                  color: s.lang == 'ur' ? AppColors.green : Colors.grey,
                  onTap: () {
                    s.setLang('ur');
                    TtsService.I.speak('اردو');
                  },
                  child: Text('🇵🇰 اردو', style: kidText(26, color: Colors.white)),
                ),
              ),
            ]),
            const SizedBox(height: 28),
            _toggle('🔔', tr('sound'), s.sound, s.setSound),
            _toggle('🗣️', tr('voice'), s.voice, s.setVoice),
            const SizedBox(height: 28),
            BouncyButton(
              color: AppColors.red,
              onTap: () => _reset(context),
              child: Text('🗑️ ${tr('resetProgress')}', style: kidText(26, color: Colors.white)),
            ),
          ]),
        );
      },
    );
  }

  Widget _toggle(String emoji, String label, bool value, Future<void> Function(bool) set) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        Text(emoji, style: const TextStyle(fontSize: 40)),
        const SizedBox(width: 12),
        Expanded(child: Text(label, style: kidText(24))),
        Transform.scale(
          scale: 1.6,
          child: Switch(value: value, onChanged: set, activeColor: AppColors.green),
        ),
        const SizedBox(width: 12),
      ]),
    );
  }
}
