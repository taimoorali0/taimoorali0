/// Word list for "Guess the Word". Emoji are placeholders for pictures.
/// ASSET SWAP: add assets/images/words/<word>.png and show Image.asset instead.
class WordItem {
  const WordItem(this.word, this.emoji);
  final String word;
  final String emoji;
}

const List<WordItem> threeLetterWords = [
  WordItem('CAT', '🐱'), WordItem('DOG', '🐶'), WordItem('SUN', '☀️'),
  WordItem('BUS', '🚌'), WordItem('COW', '🐮'), WordItem('PIG', '🐷'),
  WordItem('HAT', '🎩'), WordItem('BED', '🛏️'), WordItem('CAR', '🚗'),
  WordItem('FOX', '🦊'), WordItem('BEE', '🐝'), WordItem('EGG', '🥚'),
  WordItem('ANT', '🐜'), WordItem('OWL', '🦉'), WordItem('CUP', '🥤'),
  WordItem('KEY', '🔑'), WordItem('BAT', '🦇'), WordItem('HEN', '🐔'),
];

const List<WordItem> fourLetterWords = [
  WordItem('FISH', '🐟'), WordItem('BALL', '⚽'), WordItem('CAKE', '🎂'),
  WordItem('FROG', '🐸'), WordItem('DUCK', '🦆'), WordItem('BOOK', '📖'),
  WordItem('STAR', '⭐'), WordItem('MOON', '🌙'), WordItem('TREE', '🌳'),
  WordItem('BEAR', '🐻'), WordItem('LION', '🦁'), WordItem('BIRD', '🐦'),
  WordItem('SHIP', '🚢'), WordItem('KITE', '🪁'), WordItem('MILK', '🥛'),
  WordItem('RING', '💍'), WordItem('SHOE', '👟'), WordItem('DRUM', '🥁'),
];
// Total: 36 words.
