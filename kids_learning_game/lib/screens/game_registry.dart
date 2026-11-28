import 'package:flutter/material.dart';

import '../games/addition_game.dart';
import '../games/baby_phone_screen.dart';
import '../games/colors_game.dart';
import '../games/dino_game.dart';
import '../games/line_trace_game.dart';
import '../games/match_game.dart';
import '../games/memory_game.dart';
import '../games/missing_game.dart';
import '../games/multiplication_game.dart';
import '../games/painting/painting_menu.dart';
import '../games/phonics_screen.dart';
import '../games/pop_game.dart';
import '../games/quiz_game.dart';
import '../games/trace_game.dart';
import '../games/word_game.dart';
import '../widgets/app_theme.dart';

class GameInfo {
  const GameInfo({
    required this.id,
    required this.art,
    this.sub = '',
    required this.colors,
    this.builder,
    this.page,
    this.isNew = false,
    this.minAge = 1,
    this.maxAge = 7,
  });

  final int minAge, maxAge;
  bool fitsAge(int age) => age >= minAge && age <= maxAge;

  final String id; // also the strings key for its name
  final String art; // big picture (emoji or letters)
  final String sub; // small corner emoji
  final List<Color> colors; // card gradient
  final Widget Function(int level)? builder; // games with 3 levels
  final Widget Function()? page; // free-play screens without levels
  final bool isNew;

  Color get color => colors.last;
}

final List<GameInfo> allGames = [
  GameInfo(id: 'colors', art: '🌈', sub: '🔴', colors: const [Color(0xFFFFB3D9), Color(0xFFFF5FA2)], builder: (l) => ColorsGame(level: l), isNew: true, minAge: 1, maxAge: 4),
  GameInfo(id: 'traceUpper', art: 'A', sub: '✍️', colors: const [Color(0xFFFF9AC8), Color(0xFFF15BB5)], builder: (l) => TraceGame(mode: TraceMode.upper, level: l), minAge: 3, maxAge: 6),
  GameInfo(id: 'pop', art: '🎈', sub: 'B', colors: const [Color(0xFF5BC8FF), Color(0xFF2F6BFF)], builder: (l) => PopGame(level: l), isNew: true, minAge: 2, maxAge: 6),
  GameInfo(id: 'lines', art: '🐞', sub: '〰️', colors: const [Color(0xFF6FF0D8), Color(0xFF14B8A6)], builder: (l) => LineTraceGame(level: l), isNew: true, minAge: 2, maxAge: 5),
  GameInfo(id: 'numbers', art: '5', sub: '⭐', colors: const [Color(0xFF7AB8FF), Color(0xFF3B5BDB)], builder: (l) => TraceGame(mode: TraceMode.numbers, level: l), isNew: true, minAge: 3, maxAge: 6),
  GameInfo(id: 'traceLower', art: 'a', sub: '✏️', colors: const [Color(0xFFC9A7FF), Color(0xFF8B5CF6)], builder: (l) => TraceGame(mode: TraceMode.lower, level: l), minAge: 4, maxAge: 7),
  GameInfo(id: 'quiz', art: '📝', sub: '✅', colors: const [Color(0xFFFF9B9B), Color(0xFFE5484D)], builder: (l) => QuizGame(level: l), minAge: 3, maxAge: 7),
  GameInfo(id: 'phonics', art: '📣', sub: 'Aa', colors: const [Color(0xFFB794FF), Color(0xFF7C3AED)], page: () => const PhonicsScreen(), minAge: 2, maxAge: 6),
  GameInfo(id: 'dino', art: '🦖', sub: '🥚', colors: const [Color(0xFF8DF5A0), Color(0xFF22B35E)], builder: (l) => DinoGame(level: l), minAge: 2, maxAge: 6),
  GameInfo(id: 'missing', art: 'X?Z', sub: '❓', colors: const [Color(0xFFFFC46B), Color(0xFFFF8A00)], builder: (l) => MissingGame(level: l), minAge: 4, maxAge: 7),
  GameInfo(id: 'words', art: '🐱', sub: 'C_T', colors: const [Color(0xFFFFE066), Color(0xFFFFB703)], builder: (l) => WordGame(level: l), minAge: 4, maxAge: 7),
  GameInfo(id: 'match', art: '🐶', sub: '🔗', colors: const [Color(0xFFFFE46B), Color(0xFFF59E0B)], builder: (l) => MatchGame(level: l), minAge: 2, maxAge: 6),
  GameInfo(id: 'phone', art: '📱', sub: '123', colors: const [Color(0xFF9EE7FF), Color(0xFF06B6D4)], page: () => const BabyPhoneScreen(), minAge: 1, maxAge: 4),
  GameInfo(id: 'addition', art: '🍎', sub: '➕', colors: const [Color(0xFFFF8F8F), Color(0xFFEF4444)], builder: (l) => AdditionGame(level: l), minAge: 4, maxAge: 7),
  GameInfo(id: 'multiplication', art: '🧺', sub: '✖️', colors: const [Color(0xFFFFB27A), Color(0xFFF97316)], builder: (l) => MultiplicationGame(level: l), minAge: 6, maxAge: 7),
  GameInfo(id: 'memory', art: '🃏', sub: '🐼', colors: const [Color(0xFF8FB8FF), Color(0xFF4F46E5)], builder: (l) => MemoryGame(level: l), minAge: 2, maxAge: 7),
  GameInfo(id: 'painting', art: '🎨', sub: '🖌️', colors: const [Color(0xFFE9A8FF), Color(0xFFC026D3)], page: () => const PaintingMenu(), minAge: 1, maxAge: 7),
];

GameInfo gameById(String id) => allGames.firstWhere((g) => g.id == id);

/// Card art: emoji, or bold outlined letters.
class CardArt extends StatelessWidget {
  const CardArt(this.text, {super.key, this.size = 90});
  final String text;
  final double size;

  @override
  Widget build(BuildContext context) {
    final isText = RegExp(r'^[A-Za-z0-9_?]+$').hasMatch(text);
    if (!isText) return Text(text, style: TextStyle(fontSize: size));
    return Stack(children: [
      Text(text,
          style: kidText(size).copyWith(
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = size * 0.12
                ..color = Colors.white)),
      Text(text, style: kidText(size, color: AppColors.navy)),
    ]);
  }
}
