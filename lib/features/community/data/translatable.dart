import 'chat_languages.dart';

/// Whether a chat message has anything worth sending to the translator. Port
/// of RN `utils/translatable.ts`.
///
/// "Translate" costs a server round trip per tap, so it's offered only when
/// the text has at least one thing that reads like a word. Emoji, links,
/// mentions, numbers, laughter ("hahaha", "xD") and keyboard mashes
/// ("asdfgh") don't count.
///
/// Errs towards showing the button: a needless "Translate" wastes one
/// request, a missing one hides a message the reader couldn't understand.
bool hasTranslatableText(String content) {
  final text = content
      .replaceAll(_urls, ' ')
      .replaceAll(_emails, ' ')
      .replaceAll(_bareDomains, ' ')
      .replaceAll(_mentions, ' ');
  return _words.allMatches(text).any((m) => _isWord(m[0]!));
}

final _urls = RegExp(r'\b(?:https?://|www\.)\S+', caseSensitive: false);
final _bareDomains = RegExp(r'\b[\w-]+(?:\.[\w-]+)*\.[a-z]{2,}(?:/\S*)?', caseSensitive: false);
final _emails = RegExp(r'\S+@\S+\.\S+');
final _mentions = RegExp(r'@[\w.]+');

/// Runs of letters, plus combining marks for Devanagari, Thai and friends.
final _words = RegExp(r'[\p{L}\p{M}]+', unicode: true);

/// Scripts written without spaces, where one character can be a word
/// ("好", "はい", "네").
final _denseScript = RegExp(
  r'[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}\p{Script=Hangul}'
  r'\p{Script=Thai}\p{Script=Lao}\p{Script=Khmer}\p{Script=Myanmar}]',
  unicode: true,
);

final _latinOnly = RegExp(r'^[a-z]+$');
final _vowels = RegExp('[aeiouy]');

/// Six or more consonants in a row: "sdfghj", not "strengths".
final _consonantRun = RegExp('[^aeiouy]{6,}');

/// A short unit said three or more times: "aaa", "hahaha", "哈哈哈", "ㅋㅋㅋ".
/// Twice is allowed so "mama" survives; "haha" is in [_filler].
final _repetition = RegExp(r'^(.{1,3})\1{2,}.{0,2}$', unicode: true);

const _keyboardRows = ['qwertyuiop', 'asdfghjkl', 'zxcvbnm'];
const _keyboardRun = 5;

/// The same, or meaningless, in every language.
const _filler = {
  'haha', 'hehe', 'hihi', 'jaja', 'lol', 'lmao', 'lmfao', 'rofl', 'xd', 'ok', //
  'okay', 'k', 'kk', 'hm', 'hmm', 'ugh', 'uh', 'um', 'ah', 'oh', 'eh', 'gg',
};

bool _isKeyboardMash(String word) {
  for (final row in _keyboardRows) {
    for (final line in [row, row.split('').reversed.join()]) {
      for (var i = 0; i + _keyboardRun <= line.length; i++) {
        if (word.contains(line.substring(i, i + _keyboardRun))) return true;
      }
    }
  }
  return false;
}

bool _isWord(String raw) {
  final word = raw.toLowerCase();
  if (_filler.contains(word) || _repetition.hasMatch(word)) return false;
  if (_denseScript.hasMatch(word)) return true;
  if (word.runes.length < 2) return false;

  // Vowel and keyboard checks only mean something for Latin letters: Arabic
  // and Hebrew routinely leave vowels unwritten. Accents are folded first, so
  // "café" is judged as "cafe".
  final folded = foldDiacritics(word);
  if (_latinOnly.hasMatch(folded)) {
    if (!_vowels.hasMatch(folded)) return false;
    if (_consonantRun.hasMatch(folded)) return false;
    if (_isKeyboardMash(folded)) return false;
  }
  return true;
}
