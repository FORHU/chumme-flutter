import 'dart:ui' show Locale;

import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/features/community/data/chat_languages.dart';
import 'package:chumme/features/community/data/community_repository.dart';
import 'package:chumme/features/community/data/translatable.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('deviceChatLanguage', () {
    String? code(Locale l) => deviceChatLanguage(l)?.code;

    test('plain languages map to themselves, unknown ones to null', () {
      expect(code(const Locale('es', 'MX')), 'es');
      expect(code(const Locale('ko')), 'ko');
      expect(code(const Locale('xx')), isNull);
    });

    test('Tagalog is Filipino', () => expect(code(const Locale('tl', 'PH')), 'fil'));

    test('Chinese picks a script from the script or region', () {
      expect(code(const Locale('zh', 'CN')), 'zh-Hans');
      expect(code(const Locale('zh', 'TW')), 'zh-Hant');
      expect(code(const Locale('zh', 'HK')), 'zh-Hant');
      expect(code(const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant')), 'zh-Hant');
    });
  });

  test('search ignores case and accents, and matches endonyms and codes', () {
    List<String> search(String q) =>
        chatLanguages.where((l) => l.matches(q)).map((l) => l.code).toList();
    expect(search('espanol'), ['es']);
    expect(search('FRANCAIS'), ['fr']);
    expect(search('viet'), ['vi']);
    expect(search('한국'), ['ko']);
    expect(search('zh'), ['zh-Hans', 'zh-Hant']);
    expect(search(''), hasLength(chatLanguages.length));
  });

  test('badge is the bare language code', () {
    expect(findChatLanguage('zh-Hant')!.badge, 'ZH');
    expect(findChatLanguage('fil')!.badge, 'FIL');
  });

  group('hasTranslatableText', () {
    for (final text in [
      'hello there',
      'café',
      '好',
      'はい',
      '네',
      'مرحبا',
      'नमस्ते',
      'check https://x.com it’s great',
      'mama',
    ]) {
      test('offers "$text"', () => expect(hasTranslatableText(text), isTrue));
    }

    for (final text in [
      '',
      '😂😂',
      '12345',
      'hahaha',
      'jajaja',
      'lol',
      'xD',
      'ㅋㅋㅋ',
      '哈哈哈',
      'asdfgh',
      'sdfsdf',
      'https://youtube.com/watch?v=abc',
      'youtube.com',
      '@jiwoo',
      'me@x.io',
      'brrrr',
    ]) {
      test('skips "$text"', () => expect(hasTranslatableText(text), isFalse));
    }
  });

  group('parseTranslation', () {
    test('reads the data envelope', () {
      final t = CommunityRepository.parseTranslation({
        'success': true,
        'data': {
          'messageId': 'm1',
          'targetLanguage': 'en',
          'translation': 'hello',
          'sourceLanguage': 'Korean',
          'sameLanguage': false,
        },
      });
      expect(t.translation, 'hello');
      expect(t.sourceLanguage, 'Korean');
      expect(t.sameLanguage, isFalse);
    });

    test('passes the server’s message through', () {
      expect(
        () => CommunityRepository.parseTranslation({
          'success': false,
          'message': 'Too many translations. Try again in a minute.',
        }),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Too many translations. Try again in a minute.',
          ),
        ),
      );
    });

    test('a body without data is a generic failure', () {
      expect(
        () => CommunityRepository.parseTranslation({'ok': 1}),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Could not translate this message',
          ),
        ),
      );
    });
  });
}
