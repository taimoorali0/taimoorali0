import 'dart:math';

import 'storage_service.dart';

/// All app text in English and Urdu. Placeholders look like {a}.
const Map<String, Map<String, String>> _s = {
  'appName': {'en': 'Learn & Play', 'ur': 'سیکھو اور کھیلو'},
  'welcome': {'en': 'Hi! Let\'s learn and play!', 'ur': 'سلام! آؤ سیکھیں اور کھیلیں!'},
  'addition': {'en': 'Adding', 'ur': 'جمع'},
  'multiplication': {'en': 'Groups', 'ur': 'ضرب'},
  'words': {'en': 'Words', 'ur': 'لفظ بوجھو'},
  'memory': {'en': 'Matching', 'ur': 'جوڑی ملاؤ'},
  'painting': {'en': 'Painting', 'ur': 'رنگ بھرو'},
  'easy': {'en': 'Easy', 'ur': 'آسان'},
  'medium': {'en': 'Medium', 'ur': 'درمیانہ'},
  'hard': {'en': 'Hard', 'ur': 'مشکل'},
  'chooseLevel': {'en': 'Choose a level', 'ur': 'لیول چنو'},
  'locked': {
    'en': 'This level is locked. Get 5 right to open it!',
    'ur': 'یہ لیول بند ہے۔ پانچ صحیح جواب دو!'
  },
  'addQ': {'en': '{a} plus {b}. How many in all?', 'ur': '{a} جمع {b}۔ کل کتنے ہوئے؟'},
  'mulQ': {
    'en': '{g} groups of {n}. How many in all?',
    'ur': '{g} گروپ، ہر ایک میں {n}۔ کل کتنے؟'
  },
  'mulSay': {'en': '{g} times {n} equals {t}', 'ur': '{g} ضرب {n} برابر {t}'},
  'tapCount': {'en': 'Tap to count!', 'ur': 'گننے کے لیے چھوئیں!'},
  'wordQ': {'en': 'Which letter is missing?', 'ur': 'کون سا حرف غائب ہے؟'},
  'memoryQ': {'en': 'Find the matching pairs!', 'ur': 'ایک جیسی تصویریں ڈھونڈو!'},
  'allMatched': {'en': 'You found them all!', 'ur': 'تم نے سب ڈھونڈ لیں!'},
  'paintQ': {'en': 'Let\'s paint!', 'ur': 'آؤ رنگ کریں!'},
  'freeDraw': {'en': 'Draw', 'ur': 'ڈرائنگ'},
  'colorFill': {'en': 'Color in', 'ur': 'رنگ بھرو'},
  'traceUpper': {'en': 'ABC Trace', 'ur': 'بڑے حروف'},
  'traceLower': {'en': 'abc Trace', 'ur': 'چھوٹے حروف'},
  'numbers': {'en': '123 Trace', 'ur': 'گنتی لکھو'},
  'lines': {'en': 'Line Trace', 'ur': 'لائن بناؤ'},
  'pop': {'en': 'Balloon Pop', 'ur': 'غبارے پھوڑو'},
  'phonics': {'en': 'Phonics', 'ur': 'آوازیں سیکھو'},
  'dino': {'en': 'Dino Eggs', 'ur': 'ڈائنو انڈے'},
  'missing': {'en': 'Missing', 'ur': 'کیا غائب ہے؟'},
  'match': {'en': 'Match Up', 'ur': 'ملاؤ'},
  'phone': {'en': 'Baby Phone', 'ur': 'ننھا فون'},
  'quiz': {'en': 'Test', 'ur': 'ٹیسٹ'},
  'curriculum': {'en': 'Learning Path', 'ur': 'سیکھنے کا راستہ'},
  'parents': {'en': 'Parents', 'ur': 'والدین'},
  'traceQ': {'en': 'Trace {x} with your finger!', 'ur': 'انگلی سے {x} بناؤ!'},
  'lineQ': {'en': 'Help the ladybug reach the flower!', 'ur': 'لیڈی بگ کو پھول تک پہنچاؤ!'},
  'popQ': {'en': 'Pop the balloon with {x}!', 'ur': '{x} والا غبارہ پھوڑو!'},
  'dinoQ': {'en': 'Tap and hatch {n} eggs!', 'ur': '{n} انڈے توڑو!'},
  'missingQ': {'en': 'Which one is missing?', 'ur': 'کون سا غائب ہے؟'},
  'matchQ': {'en': 'Draw a line to the one that matches!', 'ur': 'ایک جیسی چیزوں کو لائن سے ملاؤ!'},
  'phoneHello': {'en': 'Ring ring! Hello! Who is calling?', 'ur': 'ٹرن ٹرن! ہیلو! کون بول رہا ہے؟'},
  'findLetter': {'en': 'Find the letter {x}', 'ur': 'حرف {x} ڈھونڈو'},
  'findNumber': {'en': 'Find the number {x}', 'ur': 'نمبر {x} ڈھونڈو'},
  'howMany': {'en': 'How many do you see?', 'ur': 'کتنے نظر آ رہے ہیں؟'},
  'currQ': {'en': 'Tap the shining step to learn!', 'ur': 'چمکتے قدم کو چھوئیں!'},
  'level': {'en': 'Level', 'ur': 'لیول'},
  'youWin': {'en': 'Hooray! You finished the level!', 'ur': 'واہ! تم نے لیول جیت لیا!'},
  'youWinShort': {'en': 'You did it!', 'ur': 'تم جیت گئے!'},
  'youLose': {'en': 'Oh no, no hearts left. Let\'s try again!', 'ur': 'اوہ! دل ختم ہو گئے۔ آؤ دوبارہ کھیلیں!'},
  'youLoseShort': {'en': 'Try again!', 'ur': 'دوبارہ کوشش!'},
  'whoPlays': {'en': 'Who is playing?', 'ur': 'کون کھیل رہا ہے؟'},
  'newPlayer': {'en': 'New player', 'ur': 'نیا کھلاڑی'},
  'yourName': {'en': 'Name', 'ur': 'نام'},
  'howOld': {'en': 'How old?', 'ur': 'عمر کتنی ہے؟'},
  'players': {'en': 'Players', 'ur': 'کھلاڑی'},
  'deletePlayer': {'en': 'Delete this player and their stars?', 'ur': 'یہ کھلاڑی اور اس کے ستارے مٹا دیں؟'},
  'hi': {'en': 'Hi {n}! Let\'s play!', 'ur': 'سلام {n}! آؤ کھیلیں!'},
  'colors': {'en': 'Colors & Shapes', 'ur': 'رنگ اور شکلیں'},
  'colorQ': {'en': 'Tap the {c} one!', 'ur': '{c} والا چھوئیں!'},
  'shapeQ': {'en': 'Tap the {c} {s}!', 'ur': '{c} {s} چھوئیں!'},
  'forAge': {'en': 'Age {n}', 'ur': 'عمر {n}'},
  'allGames': {'en': 'All games', 'ur': 'تمام کھیل'},
  'tryAgain': {'en': 'Let\'s try again!', 'ur': 'دوبارہ کوشش کرو!'},
  'newLevel': {'en': 'New level unlocked!', 'ur': 'نیا لیول کھل گیا!'},
  'holdParent': {
    'en': 'Grown-ups: press and hold for 3 seconds',
    'ur': 'بڑے: تین سیکنڈ دبائے رکھیں'
  },
  'settings': {'en': 'Parent Settings', 'ur': 'والدین کی ترتیبات'},
  'language': {'en': 'Language', 'ur': 'زبان'},
  'sound': {'en': 'Sound effects', 'ur': 'آوازیں'},
  'voice': {'en': 'Spoken help', 'ur': 'بولنے والی مدد'},
  'resetProgress': {'en': 'Reset progress', 'ur': 'پیش رفت ختم کریں'},
  'resetConfirm': {
    'en': 'Erase all stars and levels?',
    'ur': 'تمام ستارے اور لیول مٹا دیں؟'
  },
  'resetDone': {'en': 'Progress reset', 'ur': 'پیش رفت ختم ہو گئی'},
  'yes': {'en': 'Yes', 'ur': 'ہاں'},
  'no': {'en': 'No', 'ur': 'نہیں'},
  'saved': {'en': 'Saved to gallery!', 'ur': 'گیلری میں محفوظ ہو گیا!'},
  'saveFail': {'en': 'Could not save', 'ur': 'محفوظ نہیں ہو سکا'},
};

const Map<String, List<String>> _praise = {
  'en': ['Great job!', 'Well done!', 'Super!', 'Amazing!', 'You did it!'],
  'ur': ['شاباش!', 'بہت خوب!', 'زبردست!', 'کمال کر دیا!', 'واہ!'],
};

/// Translate a key into the current language.
String tr(String key, [Map<String, Object> params = const {}]) {
  final lang = AppState.I.lang;
  var text = _s[key]?[lang] ?? _s[key]?['en'] ?? key;
  params.forEach((k, v) => text = text.replaceAll('{$k}', '$v'));
  return text;
}

final _rnd = Random();
String praise() {
  final list = _praise[AppState.I.lang]!;
  return list[_rnd.nextInt(list.length)];
}
