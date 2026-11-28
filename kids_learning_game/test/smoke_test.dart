import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kids_learning_game/games/quiz_game.dart';
import 'package:kids_learning_game/screens/curriculum_screen.dart';
import 'package:kids_learning_game/screens/game_registry.dart';
import 'package:kids_learning_game/screens/home_screen.dart';
import 'package:kids_learning_game/screens/level_select_screen.dart';
import 'package:kids_learning_game/screens/profile_screens.dart';
import 'package:kids_learning_game/screens/settings_screen.dart';
import 'package:kids_learning_game/services/storage_service.dart';
import 'package:kids_learning_game/widgets/app_theme.dart';
import 'package:kids_learning_game/widgets/celebration_layer.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await AppState.I.init();
    await AppState.I.addProfile('Ali', '🦁', 5);
  });

  final sizes = {'portrait': const Size(400, 800), 'landscape': const Size(850, 400)};

  Future<void> pumpScreen(WidgetTester t, Size s, Widget w) async {
    t.view.physicalSize = s;
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(MaterialApp(theme: AppTheme.theme, home: w));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 250));
    }
  }

  Future<void> show(WidgetTester t, Size s, Widget w) async {
    await pumpScreen(t, s, w);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  }

  for (final e in sizes.entries) {
    testWidgets('home ${e.key}', (t) => show(t, e.value, const HomeScreen()));
    testWidgets('curriculum ${e.key}', (t) => show(t, e.value, const CurriculumScreen()));
    testWidgets('profiles ${e.key}', (t) async {
      await show(t, e.value, const ProfileSelectScreen());
      await show(t, e.value, const ProfileEditScreen());
      await show(t, e.value, const SettingsScreen());
    });
    for (final g in allGames) {
      testWidgets('${g.id} ${e.key}', (t) async {
        if (g.page != null) {
          await show(t, e.value, g.page!());
        } else {
          await show(t, e.value, LevelSelectScreen(game: g));
          for (final l in [1, 5, 9]) {
            await show(t, e.value, g.builder!(l));
          }
        }
      });
    }
  }

  CelebrationLayerState layer(WidgetTester t) =>
      t.state<CelebrationLayerState>(find.byType(CelebrationLayer));

  testWidgets('RULE: losing all hearts ends the level (lose screen)', (t) async {
    await pumpScreen(t, const Size(850, 400), const QuizGame(level: 1));
    final s = layer(t);
    expect(s.hearts, 3);
    s.wrong();
    s.wrong();
    expect(s.isOver, false);
    s.wrong();
    await t.pump(const Duration(seconds: 1));
    expect(s.result, RoundResult.lost);
    expect(find.byIcon(Icons.replay_rounded), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow_rounded), findsNothing); // no "next" after losing
    expect(AppState.I.unlocked('quiz'), 1);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('RULE: winning unlocks next level with stars', (t) async {
    await pumpScreen(t, const Size(850, 400), const QuizGame(level: 1));
    final s = layer(t);
    s.wrong(); // one mistake -> 2 stars
    for (var i = 0; i < s.goal; i++) {
      s.correct();
      await t.pump(const Duration(milliseconds: 50));
    }
    await t.pump(const Duration(seconds: 2));
    expect(s.result, RoundResult.won);
    expect(AppState.I.levelStars('quiz', 1), 2);
    expect(AppState.I.unlocked('quiz'), 2);
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });

  test('PROFILES: progress is separate per child', () async {
    final ali = AppState.I.current!;
    final sara = await AppState.I.addProfile('Sara', '🐰', 3);
    expect(AppState.I.current!.id, sara.id);
    expect(AppState.I.unlocked('quiz'), 1); // Sara starts fresh
    expect(AppState.I.age, 3);
    await AppState.I.selectProfile(ali.id);
    expect(AppState.I.unlocked('quiz'), 2); // Ali keeps his progress
    await AppState.I.deleteProfile(sara.id);
    expect(AppState.I.profiles.length, 1);
  });

  test('AGES: every age 1-7 has games', () {
    for (var a = 1; a <= 7; a++) {
      expect(allGames.where((g) => g.fitsAge(a)).length, greaterThanOrEqualTo(3), reason: 'age $a');
    }
  });
}
