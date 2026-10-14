import 'dart:ui' show Locale;

/// A language a chat message can be translated into. RN
/// `modules/community/translation/languages.ts`.
///
/// [code] is a bare ISO 639-1 tag, plus `zh-Hans` / `zh-Hant` where the
/// script matters more than the region. The API takes it as is.
class ChatLanguage {
  const ChatLanguage(this.code, this.name, this.native);

  final String code;

  /// English name: what the list sorts and searches on.
  final String name;

  /// Endonym, so someone who can't read English still finds their language.
  final String native;

  /// What the header badge shows, e.g. `ES`, `ZH`.
  String get badge => code.split('-').first.toUpperCase();

  /// Case- and accent-insensitive match on English name, endonym or code.
  bool matches(String query) {
    final q = foldDiacritics(query.trim());
    if (q.isEmpty) return true;
    return foldDiacritics(name).contains(q) ||
        foldDiacritics(native).contains(q) ||
        code.toLowerCase().startsWith(q);
  }
}

const chatLanguages = [
  ChatLanguage('ar', 'Arabic', 'العربية'),
  ChatLanguage('bn', 'Bengali', 'বাংলা'),
  ChatLanguage('zh-Hans', 'Chinese (Simplified)', '简体中文'),
  ChatLanguage('zh-Hant', 'Chinese (Traditional)', '繁體中文'),
  ChatLanguage('nl', 'Dutch', 'Nederlands'),
  ChatLanguage('en', 'English', 'English'),
  ChatLanguage('fil', 'Filipino', 'Filipino'),
  ChatLanguage('fr', 'French', 'Français'),
  ChatLanguage('de', 'German', 'Deutsch'),
  ChatLanguage('el', 'Greek', 'Ελληνικά'),
  ChatLanguage('he', 'Hebrew', 'עברית'),
  ChatLanguage('hi', 'Hindi', 'हिन्दी'),
  ChatLanguage('id', 'Indonesian', 'Bahasa Indonesia'),
  ChatLanguage('it', 'Italian', 'Italiano'),
  ChatLanguage('ja', 'Japanese', '日本語'),
  ChatLanguage('ko', 'Korean', '한국어'),
  ChatLanguage('ms', 'Malay', 'Bahasa Melayu'),
  ChatLanguage('fa', 'Persian', 'فارسی'),
  ChatLanguage('pl', 'Polish', 'Polski'),
  ChatLanguage('pt', 'Portuguese', 'Português'),
  ChatLanguage('ru', 'Russian', 'Русский'),
  ChatLanguage('es', 'Spanish', 'Español'),
  ChatLanguage('sw', 'Swahili', 'Kiswahili'),
  ChatLanguage('sv', 'Swedish', 'Svenska'),
  ChatLanguage('ta', 'Tamil', 'தமிழ்'),
  ChatLanguage('th', 'Thai', 'ไทย'),
  ChatLanguage('tr', 'Turkish', 'Türkçe'),
  ChatLanguage('uk', 'Ukrainian', 'Українська'),
  ChatLanguage('ur', 'Urdu', 'اردو'),
  ChatLanguage('vi', 'Vietnamese', 'Tiếng Việt'),
];

ChatLanguage? findChatLanguage(String? code) =>
    code == null ? null : chatLanguages.where((l) => l.code == code).firstOrNull;

/// The device's language, if it's one we offer. Tagalog maps to Filipino;
/// Chinese picks a script from the script or region subtag.
ChatLanguage? deviceChatLanguage(Locale locale) {
  final base = locale.languageCode.toLowerCase();
  if (base == 'zh') {
    final script = locale.scriptCode?.toLowerCase();
    final region = locale.countryCode?.toUpperCase();
    final traditional = script == 'hant' || const {'TW', 'HK', 'MO'}.contains(region);
    return findChatLanguage(traditional ? 'zh-Hant' : 'zh-Hans');
  }
  if (base == 'tl') return findChatLanguage('fil');
  return findChatLanguage(base);
}

/// Lowercases and strips Latin accents, so "é" matches "e". RN does this with
/// `normalize('NFD')`, which Dart doesn't have; this table covers the Latin
/// letters the language names and chat text use.
String foldDiacritics(String s) {
  final out = StringBuffer();
  for (final rune in s.toLowerCase().runes) {
    final char = String.fromCharCode(rune);
    out.write(_folds[char] ?? char);
  }
  return out.toString();
}

final Map<String, String> _folds = {
  for (final MapEntry(key: base, value: variants) in const {
    'a': 'àáâãäåāăąǎạảấầẩẫậắằẳẵặ',
    'c': 'çćĉċč',
    'd': 'ďđ',
    'e': 'èéêëēĕėęěẹẻẽếềểễệ',
    'g': 'ĝğġģ',
    'h': 'ĥħ',
    'i': 'ìíîïĩīĭįıǐỉị',
    'j': 'ĵ',
    'k': 'ķ',
    'l': 'ĺļľŀł',
    'n': 'ñńņňŉ',
    'o': 'òóôõöøōŏőǒọỏốồổỗộớờởỡợơ',
    'r': 'ŕŗř',
    's': 'śŝşšș',
    't': 'ţťț',
    'u': 'ùúûüũūŭůűųǔụủứừửữựư',
    'w': 'ŵ',
    'y': 'ýÿŷỳỵỷỹ',
    'z': 'źżž',
  }.entries)
    for (final v in variants.split('')) v: base,
};
