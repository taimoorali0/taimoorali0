import 'package:flutter/material.dart';

class AppColors {
  static const bg = Color(0xFFFFF6E5);
  static const red = Color(0xFFFF5A5F);
  static const orange = Color(0xFFFF9F1C);
  static const yellow = Color(0xFFFFD23F);
  static const green = Color(0xFF3BCEAC);
  static const blue = Color(0xFF4EA8DE);
  static const purple = Color(0xFF9B5DE5);
  static const pink = Color(0xFFF15BB5);
  static const brown = Color(0xFFB5835A);
  static const dark = Color(0xFF2B2A5C);
  static const navy = Color(0xFF1C2A8F);
  static const navy2 = Color(0xFF3B1D9E);
  static const teal = Color(0xFF22C1C3);

  static const bubbles = [red, blue, green, orange, purple, pink];

  static Color darker(Color c, [double t = 0.25]) =>
      Color.lerp(c, Colors.black, t)!;
}

class AppTheme {
  static ThemeData get theme => ThemeData(
        useMaterial3: true,
        fontFamily: 'Fredoka',
        scaffoldBackgroundColor: AppColors.bg,
        colorScheme: ColorScheme.fromSeed(seedColor: AppColors.purple),
        textTheme: const TextTheme(
          bodyMedium: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        ).apply(bodyColor: AppColors.dark, displayColor: AppColors.dark),
      );
}

/// Bold rounded text style used across the app.
TextStyle kidText(double size, {Color color = AppColors.dark}) => TextStyle(
      fontFamily: 'Fredoka',
      fontVariations: const [FontVariation('wght', 650)],
      fontSize: size,
      fontWeight: FontWeight.w900,
      color: color,
      height: 1.1,
    );
