import 'dart:async';

import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/features/community/data/community_repository.dart';
import 'package:chumme/features/community/data/message_translation.dart';
import 'package:chumme/features/community/data/room_message.dart';
import 'package:chumme/features/community/providers/chat_language_provider.dart';
import 'package:chumme/features/community/providers/message_translations.dart';
import 'package:chumme/features/community/providers/pinned_messages.dart';
import 'package:chumme/features/community/providers/voice_playback.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_repository.dart';
import 'fake_voice_player.dart';

RoomMessage msg(String id, {bool optimistic = false}) =>
    RoomMessage(id: id, content: id, createdAt: DateTime(2026), isOptimistic: optimistic);

Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  group('pins', () {
    late ProviderContainer container;
    PinnedMessages pins() => container.read(pinnedMessagesProvider.notifier);
    List<String> ids(String room) =>
        container.read(roomPinsProvider(room)).map((p) => p.message.id).toList();

    setUp(() {
      container = ProviderContainer();
      addTearDown(container.dispose);
    });

    test('newest first, per room, up to the limit', () {
      for (var i = 1; i <= maxPinnedMessages; i++) {
        expect(pins().pin('r1', msg('m$i')), isTrue);
      }
      expect(ids('r1'), ['m5', 'm4', 'm3', 'm2', 'm1']);
      expect(pins().pin('r1', msg('m6')), isFalse, reason: 'full');
      expect(ids('r2'), isEmpty);
    });

    test('a message pins once; a local one not at all', () {
      expect(pins().pin('r1', msg('a')), isTrue);
      expect(pins().pin('r1', msg('a')), isFalse);
      expect(pins().pin('r1', msg('local-1')), isFalse);
      expect(pins().pin('r1', msg('x', optimistic: true)), isFalse);
      expect(ids('r1'), ['a']);
    });

    test('unpin', () {
      pins()
        ..pin('r1', msg('a'))
        ..pin('r1', msg('b'))
        ..unpin('r1', 'a');
      expect(ids('r1'), ['b']);
    });
  });

  group('translations', () {
    late FakeRepository repo;
    late ProviderContainer container;
    MessageTranslations translations() => container.read(messageTranslationsProvider.notifier);
    TranslationState? stateOf(String id) => container.read(messageTranslationsProvider)[id];

    setUp(() {
      repo = FakeRepository();
      container = ProviderContainer(
        overrides: [
          communityRepositoryProvider.overrideWithValue(repo),
          chatLanguageStorageProvider.overrideWithValue(InMemoryChatLanguageStorage('es')),
        ],
      );
      addTearDown(container.dispose);
      container.listen(messageTranslationsProvider, (_, _) {});
    });

    test('the saved language wins over the device default', () async {
      await settle();
      expect(container.read(chatLanguageProvider), 'es');
    });

    test('translate, hide, show again without a second request', () async {
      await settle();
      final pending = translations().translate('m1');
      expect(stateOf('m1'), isA<TranslationLoading>());
      await pending;
      expect((stateOf('m1')! as TranslationShown).result.translation, '[es]');

      translations().hide('m1');
      expect(stateOf('m1'), isA<TranslationHidden>());
      translations().show('m1');
      expect(stateOf('m1'), isA<TranslationShown>());
      expect(repo.calls.where((c) => c.startsWith('translate')), ['translate m1 es']);
    });

    test('a failure keeps the server’s message for the retry label', () async {
      repo.onTranslate = (_, _) async =>
          throw ApiException(message: 'Too many translations', kind: ApiErrorKind.server);
      await settle();
      await translations().translate('m1');
      expect((stateOf('m1')! as TranslationFailed).message, 'Too many translations');
    });

    test('picking a language clears translations, and drops one in flight', () async {
      await settle();
      await translations().translate('m1');
      final slow = Completer<MessageTranslation>();
      repo.onTranslate = (_, _) => slow.future;
      final pending = translations().translate('m2');

      container.read(chatLanguageProvider.notifier).set('fr');
      expect(container.read(messageTranslationsProvider), isEmpty);

      slow.complete(
        const MessageTranslation(messageId: 'm2', targetLanguage: 'es', translation: 'old'),
      );
      await pending;
      expect(stateOf('m2'), isNull, reason: 'it was in the old language');
    });
  });

  group('voice playback', () {
    late FakeVoicePlayer player;
    late ProviderContainer container;
    VoicePlayback playback() => container.read(voicePlaybackProvider.notifier);
    VoicePlaybackState state() => container.read(voicePlaybackProvider);

    setUp(() {
      player = FakeVoicePlayer();
      container = ProviderContainer(
        overrides: [voicePlayerFactoryProvider.overrideWithValue(() => player)],
      );
      addTearDown(container.dispose);
      container.listen(voicePlaybackProvider, (_, _) {});
    });

    test('tap plays, tap again pauses, a third resumes without reloading', () async {
      await playback().toggle('a', 'https://cdn/a.m4a');
      expect(state().messageId, 'a');
      expect(state().status, VoiceStatus.playing);
      expect(state().duration, const Duration(seconds: 4));
      expect(player.log, ['pause', 'load https://cdn/a.m4a', 'play']);

      await playback().toggle('a', 'https://cdn/a.m4a');
      expect(state().status, VoiceStatus.paused);
      await playback().toggle('a', 'https://cdn/a.m4a');
      expect(state().status, VoiceStatus.playing);
      expect(player.log.where((l) => l.startsWith('load')), hasLength(1));
    });

    test('playing another clip stops the first', () async {
      await playback().toggle('a', 'https://cdn/a.m4a');
      player.tick(const Duration(seconds: 1));
      await playback().toggle('b', 'https://cdn/b.m4a');
      expect(state().messageId, 'b');
      expect(state().position, Duration.zero);
      expect(player.log.last, 'play');
    });

    test('a load overtaken by another tap never plays', () async {
      final slow = Completer<Duration?>();
      player.loads = (url) => url.endsWith('a') ? slow.future : Future.value(null);
      final first = playback().toggle('a', 'https://cdn/a');
      await playback().toggle('b', 'https://cdn/b');
      slow.complete(const Duration(seconds: 9));
      await first;
      expect(state().messageId, 'b');
      expect(player.log.where((l) => l == 'play'), hasLength(1));
    });

    test('pausing mid-load abandons it', () async {
      final slow = Completer<Duration?>();
      player.loads = (_) => slow.future;
      final pending = playback().toggle('a', 'https://cdn/a');
      await playback().pause();
      slow.complete(null);
      await pending;
      expect(state().messageId, isNull);
      expect(player.log, isNot(contains('play')));
    });

    test('a broken file fails, and the next tap retries', () async {
      player.loads = (_) async => throw Exception('404');
      await playback().toggle('a', 'https://cdn/a');
      expect(state().status, VoiceStatus.failed);

      player.loads = (_) async => const Duration(seconds: 2);
      await playback().toggle('a', 'https://cdn/a');
      expect(state().status, VoiceStatus.playing);
    });

    test('positions tick, and the end rewinds for a replay', () async {
      await playback().toggle('a', 'https://cdn/a');
      player.tick(const Duration(seconds: 3));
      expect(state().position, const Duration(seconds: 3));

      player.finish();
      expect(state().status, VoiceStatus.paused);
      expect(state().position, Duration.zero);
      expect(player.log.sublist(player.log.length - 2), ['pause', 'seek 0']);
    });

    test('seek goes to a fraction of the clip', () async {
      await playback().toggle('a', 'https://cdn/a');
      await playback().seek('a', 0.5, Duration.zero);
      expect(player.log.last, 'seek 2000');
      await playback().seek('other', 0.5, Duration.zero);
      expect(player.log.last, 'seek 2000', reason: 'not the loaded clip');
    });

    test('closing the room releases the player', () async {
      await playback().toggle('a', 'https://cdn/a');
      container.dispose();
      expect(player.disposed, isTrue);
    });
  });
}
