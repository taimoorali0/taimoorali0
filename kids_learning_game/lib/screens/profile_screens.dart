import 'package:flutter/material.dart';

import '../services/storage_service.dart';
import '../services/strings.dart';
import '../services/tts_service.dart';
import '../widgets/app_theme.dart';
import '../widgets/bouncy_button.dart';
import '../widgets/sky_background.dart';
import 'home_screen.dart';

const List<String> kAvatars = ['🐻', '🐰', '🦁', '🐼', '🐯', '🦊', '🐸', '🐵', '🐨', '🦄', '🐧', '🐶'];

/// "Who is playing?" – pick a child, or add a new one.
class ProfileSelectScreen extends StatelessWidget {
  const ProfileSelectScreen({super.key});

  Future<void> _pick(BuildContext context, Profile p) async {
    await AppState.I.selectProfile(p.id);
    TtsService.I.speak(tr('hi', {'n': p.name}));
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const HomeScreen()), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SkyBackground(
        child: SafeArea(
          child: ListenableBuilder(
            listenable: AppState.I,
            builder: (context, _) => Column(children: [
              const SizedBox(height: 12),
              Text(tr('whoPlays'), style: kidText(38, color: AppColors.dark)),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 20,
                      runSpacing: 20,
                      children: [
                        for (final p in AppState.I.profiles)
                          _AvatarCard(
                            emoji: p.avatar,
                            label: p.name,
                            sub: tr('forAge', {'n': p.age}),
                            onTap: () => _pick(context, p),
                          ),
                        _AvatarCard(
                          emoji: '➕',
                          label: tr('newPlayer'),
                          color: AppColors.green,
                          onTap: () => Navigator.push(context,
                              MaterialPageRoute(builder: (_) => const ProfileEditScreen())),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _AvatarCard extends StatelessWidget {
  const _AvatarCard({required this.emoji, required this.label, this.sub, required this.onTap, this.color = AppColors.blue});
  final String emoji, label;
  final String? sub;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        width: 170,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(36),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 12, offset: Offset(0, 6))],
        ),
        child: Column(children: [
          Container(
            width: 110,
            height: 110,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: [Color.lerp(color, Colors.white, 0.5)!, color]),
            ),
            child: Text(emoji, style: const TextStyle(fontSize: 64)),
          ),
          const SizedBox(height: 8),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: kidText(24)),
          if (sub != null) Text(sub!, style: kidText(16, color: Colors.grey)),
        ]),
      ),
    );
  }
}

/// Create or edit a child profile: avatar, name and age (1-7).
class ProfileEditScreen extends StatefulWidget {
  const ProfileEditScreen({super.key, this.profile, this.first = false});
  final Profile? profile;
  final bool first; // first launch: go to home after saving

  @override
  State<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends State<ProfileEditScreen> {
  late final _name = TextEditingController(text: widget.profile?.name ?? '');
  late String avatar = widget.profile?.avatar ?? kAvatars.first;
  late int age = widget.profile?.age ?? 4;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final p = widget.profile;
    if (p != null) {
      await AppState.I.updateProfile(p, name: _name.text, avatar: avatar, age: age);
      if (mounted) Navigator.pop(context);
      return;
    }
    final np = await AppState.I.addProfile(_name.text, avatar, age);
    TtsService.I.speak(tr('hi', {'n': np.name}));
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const HomeScreen()), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SkyBackground(
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                if (!widget.first)
                  BouncyButton(
                    minSize: 64,
                    padding: const EdgeInsets.all(4),
                    color: AppColors.orange,
                    onTap: () => Navigator.pop(context),
                    child: const Icon(Icons.arrow_back_rounded, size: 40, color: Colors.white),
                  ),
                const SizedBox(width: 12),
                Expanded(child: Text(widget.profile == null ? tr('newPlayer') : widget.profile!.name, style: kidText(32))),
                BouncyButton(
                  color: AppColors.green,
                  onTap: _save,
                  child: const Icon(Icons.check_rounded, size: 50, color: Colors.white),
                ),
              ]),
            ),
            Expanded(
              child: ListView(padding: const EdgeInsets.symmetric(horizontal: 20), children: [
                Center(
                  child: Container(
                    width: 130,
                    height: 130,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: Text(avatar, style: const TextStyle(fontSize: 80)),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 10, children: [
                  for (final a in kAvatars)
                    GestureDetector(
                      onTap: () => setState(() => avatar = a),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        width: 76,
                        height: 76,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: a == avatar ? AppColors.yellow : Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: a == avatar ? AppColors.orange : Colors.white, width: 4),
                        ),
                        child: Text(a, style: const TextStyle(fontSize: 42)),
                      ),
                    ),
                ]),
                const SizedBox(height: 20),
                Text(tr('yourName'), style: kidText(24)),
                const SizedBox(height: 6),
                TextField(
                  controller: _name,
                  maxLength: 16,
                  textCapitalization: TextCapitalization.words,
                  style: kidText(28),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: Colors.white,
                    counterText: '',
                    hintText: '...',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 20),
                Text(tr('howOld'), style: kidText(24)),
                const SizedBox(height: 8),
                Wrap(spacing: 10, runSpacing: 10, children: [
                  for (var a = 1; a <= 7; a++)
                    BouncyButton(
                      width: 80,
                      height: 80,
                      radius: 40,
                      padding: EdgeInsets.zero,
                      color: a == age ? AppColors.purple : Colors.white,
                      onTap: () => setState(() => age = a),
                      child: Text('$a', style: kidText(36, color: a == age ? Colors.white : AppColors.dark)),
                    ),
                ]),
                const SizedBox(height: 30),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
