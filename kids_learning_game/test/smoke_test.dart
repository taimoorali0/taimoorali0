import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kids_learning_game/screens/curriculum_screen.dart';
import 'package:kids_learning_game/screens/game_registry.dart';
import 'package:kids_learning_game/screens/home_screen.dart';
import 'package:kids_learning_game/screens/level_select_screen.dart';
import 'package:kids_learning_game/services/storage_service.dart';
import 'package:kids_learning_game/widgets/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await AppState.I.init();
  });

  final sizes = {'portrait': const Size(400, 800), 'landscape': const Size(850, 400)};

  Future<void> show(WidgetTester t, Size s, Widget w) async {
    t.view.physicalSize = s;
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(MaterialApp(theme: AppTheme.theme, home: w));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 250));
    }
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  }

  for (final e in sizes.entries) {
    testWidgets('home ${e.key}', (t) => show(t, e.value, const HomeScreen()));
    testWidgets('curriculum ${e.key}', (t) => show(t, e.value, const CurriculumScreen()));
    for (final g in allGames) {
      testWidgets('${g.id} ${e.key}', (t) async {
        if (g.page != null) {
          await show(t, e.value, g.page!());
        } else {
          await show(t, e.value, LevelSelectScreen(game: g));
          for (var l = 1; l <= 3; l++) {
            await show(t, e.value, g.builder!(l));
          }
        }
      });
    }
  }
}
