# Learn & Play – Kids Learning Game (Flutter, Android, offline)

Five learning games for 5-year-olds with big buttons, spoken instructions
(English / Urdu), confetti + stars for correct answers, and a gentle "try
again" for wrong ones. No ads, no internet, no purchases, no outbound links.

## Folder structure

```
kids_learning_game/
├── pubspec.yaml
├── android_overrides/AndroidManifest.xml   ← copy into android/app/src/main/
├── assets/
│   ├── images/   (placeholder – emoji & drawn shapes are used for now)
│   └── sounds/   (optional cheer.mp3, pop.mp3)
└── lib/
    ├── main.dart
    ├── screens/   splash, home, level select, settings (parent lock)
    ├── games/     addition, multiplication, word (+data), memory,
    │              painting/ (menu, free draw, colour fill, outlines, palette)
    ├── widgets/   theme, bouncy button, mascot, stars badge, confetti layer,
    │              answer bubbles, shake, hold-to-open lock, count group, scaffold
    └── services/  storage (shared_preferences), TTS, sounds, strings (EN/UR),
                   gallery saving, helpers
```

## Packages (all free, work offline)

| Package | Use |
|---|---|
| flutter_tts | Speaks instructions using the phone's own TTS engine |
| shared_preferences | Saves stars, levels, settings |
| confetti | Confetti burst on correct answers |
| audioplayers | Plays `assets/sounds/*.mp3` (optional) |
| gal | Saves paintings to the gallery |

## Games (16 + Learning Path)

New in v2: ABC Trace, abc Trace, 123 Trace, Line Trace, Balloon Pop, Phonics,
Dino Eggs, Missing, Match Up, Baby Phone, Test, and a Learning Path that
unlocks 32 steps one by one (a step is done after 3 correct answers).
New look: deep-blue playroom home screen, mascot on a glowing stage,
tabbed game cards, rounded Fredoka font (SIL Open Font License).


1. **Adding** – emoji objects (2 🍎 + 3 🍎), tap objects to count them aloud, pick one of 3 bubbles. Sums ≤5 / ≤10 / ≤20 (level 3 shows numbers too).
2. **Groups (multiplication)** – baskets of equal groups. Tables 1–2 / 1–3 / 1–5. After answering it shows `3 + 3 = 6` then `2 × 3 = 6` and says it aloud.
3. **Words** – picture + word with a missing letter (C _ T). Drag the letter onto the blank or tap it. 3-letter / 4-letter / two missing letters. 36 words.
4. **Matching** – flip cards, find pairs. 4 / 6 / 8 pairs, themes: animals, fruits, vehicles. Matched cards stay open and sparkle.
5. **Painting** – free draw (12 colours, 3 brush sizes, eraser) and colour-in (9 outline pictures). Undo, clear, save to gallery. (Creative play – no levels.)

Each levelled game unlocks the next level after **5 correct answers** (progress dots on the level card). Settings open only by **holding the ⚙️ button for 3 seconds**: language, sound effects, spoken help, reset progress.

## Run on a phone

1. Install Flutter (3.24 or newer): https://docs.flutter.dev/get-started/install – then run `flutter doctor` and fix anything it reports (Android Studio / Android SDK, accept licenses with `flutter doctor --android-licenses`).
2. Generate the Android platform folder (only once), inside this folder:
   ```bash
   cd kids_learning_game
   flutter create --platforms=android --org com.example.kids .
   ```
   This keeps the existing `lib/` and `pubspec.yaml`.
3. Replace the generated manifest with the provided one:
   ```bash
   cp android_overrides/AndroidManifest.xml android/app/src/main/AndroidManifest.xml
   ```
4. Get packages: `flutter pub get`
5. On the phone: Settings → About phone → tap **Build number** 7 times → Developer options → enable **USB debugging**. Connect by USB and accept the prompt.
6. `flutter devices` (phone should appear), then `flutter run`.

**Urdu voice:** install/enable the Urdu voice in Android *Settings → System → Languages → Text-to-speech → Google Speech Services → Install voice data → Urdu*. Download it once; after that it works offline. English words in the word game are always spoken in English.

## Build the release APK

```bash
flutter build apk --release
# or smaller per-CPU APKs:
flutter build apk --release --split-per-abi
```
Output: `build/app/outputs/flutter-apk/app-release.apk`. Copy it to the phone and open it to install (allow "Install unknown apps").

The default release build is signed with the debug key, which is fine for
side-loading. For the Play Store, create a keystore and configure signing as
described at https://docs.flutter.dev/deployment/android#signing-the-app.

## Swapping in real assets later

- **Sounds:** drop `cheer.mp3` and `pop.mp3` into `assets/sounds/` – picked up automatically (`lib/services/sound_service.dart`).
- **Mascot:** replace the `CustomPaint` in `lib/widgets/mascot.dart` with `Image.asset('assets/images/mascot.png')`.
- **Word pictures:** `lib/games/word_data.dart` – swap emoji for `Image.asset('assets/images/words/cat.png')` in `word_game.dart`.
- **Counting objects:** `countingObjects` in `lib/services/game_utils.dart`.
- **Colour-in pictures:** add `Path` regions in `lib/games/painting/outlines.dart`.
- **Font:** add a rounded font (e.g. Baloo / Fredoka TTF in `assets/fonts/`) and set `fontFamily` in `lib/widgets/app_theme.dart`.
