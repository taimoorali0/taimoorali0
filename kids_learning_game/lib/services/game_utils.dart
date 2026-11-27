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

/// Letter -> example word + picture, used by Phonics, Match, Tracing, Test.
const Map<String, (String, String)> letterWords = {
  'A': ('apple', '🍎'), 'B': ('ball', '⚽'), 'C': ('cat', '🐱'),
  'D': ('dog', '🐶'), 'E': ('egg', '🥚'), 'F': ('fish', '🐟'),
  'G': ('grapes', '🍇'), 'H': ('hat', '🎩'), 'I': ('ice cream', '🍦'),
  'J': ('juice', '🧃'), 'K': ('kite', '🪁'), 'L': ('lion', '🦁'),
  'M': ('moon', '🌙'), 'N': ('nose', '👃'), 'O': ('orange', '🍊'),
  'P': ('pig', '🐷'), 'Q': ('queen', '👸'), 'R': ('rainbow', '🌈'),
  'S': ('sun', '☀️'), 'T': ('tree', '🌳'), 'U': ('umbrella', '☂️'),
  'V': ('van', '🚐'), 'W': ('watch', '⌚'), 'X': ('xylophone', '🎹'),
  'Y': ('yo-yo', '🪀'), 'Z': ('zebra', '🦓'),
};

const String upperAZ = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
const String lowerAZ = 'abcdefghijklmnopqrstuvwxyz';

/// [n] unique random items from [pool] that always include [must].
List<String> pickWithAnswer(List<String> pool, String must, int n) {
  final set = <String>{must};
  final p = List.of(pool)..shuffle(rnd);
  for (final x in p) {
    if (set.length >= n) break;
    set.add(x);
  }
  return set.toList()..shuffle(rnd);
}
