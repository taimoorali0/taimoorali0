import 'dart:math';

final Random rnd = Random();

/// Three unique answer options (including [correct]), shuffled, all >= 1.
List<int> makeOptions(int correct) {
  final set = <int>{correct};
  var spread = 3;
  while (set.length < 3) {
    final v = correct + rnd.nextInt(spread * 2 + 1) - spread;
    if (v >= 1) set.add(v);
    spread++;
  }
  return set.toList()..shuffle(rnd);
}

/// Emoji objects used for counting games.
/// ASSET SWAP: replace these with images in assets/images/ if you like.
const List<String> countingObjects = [
  '🍎', '🎈', '⭐', '🐟', '🌸', '🍌', '🚗', '🐤', '🍓', '⚽',
];
