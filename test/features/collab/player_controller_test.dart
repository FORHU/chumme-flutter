import 'package:chumme/features/collab/data/music_models.dart';
import 'package:chumme/features/collab/data/music_repository.dart';
import 'package:chumme/features/collab/providers/liked_songs.dart';
import 'package:chumme/features/collab/providers/player_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  late FakeAudioEngine engine;
  late FakeMusicRepository repo;

  ProviderContainer makeContainer({Set<String> liked = const {}, double random = 0}) {
    engine = FakeAudioEngine();
    repo = FakeMusicRepository();
    final container = ProviderContainer(
      overrides: [
        audioEngineProvider.overrideWithValue(engine),
        musicRepositoryProvider.overrideWithValue(repo),
        likedIdsProvider.overrideWithValue(liked),
        playerRandomProvider.overrideWithValue(FixedRandom(random)),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  final a = track('a');
  final b = track('b');
  final c = track('c');

  Future<void> settle() => pumpEventQueue();

  test('setTrack plays it and queues what follows, then what came before', () async {
    final container = makeContainer();
    final player = container.read(playerProvider.notifier);

    player.setTrack(b, queue: [a, b, c], playlistId: 'p1', playlistName: 'Faves');
    await settle();

    final state = container.read(playerProvider);
    expect(state.currentTrack, b);
    expect([for (final t in state.queue) t.id], ['c', 'a']);
    expect(state.isPlaying, isTrue);
    expect(state.isLoaded, isTrue);
    expect(state.activePlaylistName, 'Faves');
    expect(engine.log, containsAllInOrder(['pause', 'load https://cdn.test/b.mp3', 'play']));
  });

  test('prefers the stream URL and falls back to the file when it fails', () async {
    final container = makeContainer();
    repo.onStream = (_) async => 'https://stream.test/b.m3u8';
    engine.loads = (url) async => url.contains('stream') ? throw StateError('no hls') : null;

    container.read(playerProvider.notifier).setTrack(b);
    await settle();

    expect(
      engine.log,
      containsAllInOrder(['load https://stream.test/b.m3u8', 'load https://cdn.test/b.mp3']),
    );
    expect(container.read(playerProvider).isLoaded, isTrue);
    expect(container.read(playerProvider).hasError, isFalse);
  });

  test('a track nothing can load shows an error, and retry tries again', () async {
    final container = makeContainer();
    engine.loads = (_) async => throw StateError('offline');
    final player = container.read(playerProvider.notifier);

    player.setTrack(a);
    await settle();
    expect(container.read(playerProvider).hasError, isTrue);
    expect(container.read(playerProvider).isLoaded, isFalse);

    engine.loads = (_) async => const Duration(seconds: 90);
    player.retryLoad();
    await settle();
    expect(container.read(playerProvider).hasError, isFalse);
    expect(container.read(playerProvider).isLoaded, isTrue);
    expect(container.read(playerProvider).duration, const Duration(seconds: 90));
  });

  test('a track with no file and no stream is an error, not silence', () async {
    final container = makeContainer();
    container.read(playerProvider.notifier).setTrack(const Track(id: 'nofile', title: 'No File'));
    await settle();
    expect(container.read(playerProvider).hasError, isTrue);
  });

  test('next and previous walk the queue and the history', () async {
    final container = makeContainer();
    final player = container.read(playerProvider.notifier);
    player.setTrack(a, queue: [a, b, c]);
    await settle();

    player.playNext();
    await settle();
    expect(container.read(playerProvider).currentTrack, b);
    expect([for (final t in container.read(playerProvider).history) t.id], ['a']);

    player.playPrevious();
    await settle();
    final state = container.read(playerProvider);
    expect(state.currentTrack, a);
    expect([for (final t in state.queue) t.id], ['b', 'c']);
    expect(state.history, isEmpty);
  });

  test('previous with nothing before it restarts the track', () async {
    final container = makeContainer();
    final player = container.read(playerProvider.notifier);
    player.setTrack(a);
    await settle();
    engine.log.clear();

    player.playPrevious();
    await settle();

    expect(engine.log, containsAllInOrder(['seek 0', 'play']));
    expect(container.read(playerProvider).currentTrack, a);
  });

  test('pausing and resuming drive the engine once it has loaded', () async {
    final container = makeContainer();
    final player = container.read(playerProvider.notifier);
    player.setTrack(a);
    await settle();
    engine.log.clear();

    player.togglePlay();
    expect(container.read(playerProvider).isPlaying, isFalse);
    player.togglePlay();
    expect(container.read(playerProvider).isPlaying, isTrue);
    expect(engine.log, ['pause', 'play']);
  });

  group('when a track finishes', () {
    test('repeat off stops', () async {
      final container = makeContainer();
      container.read(playerProvider.notifier).setTrack(a, queue: [a, b]);
      await settle();

      engine.finish();
      expect(container.read(playerProvider).isPlaying, isFalse);
      expect(container.read(playerProvider).currentTrack, a);
    });

    test('repeat one starts it over', () async {
      final container = makeContainer();
      final player = container.read(playerProvider.notifier);
      player
        ..toggleRepeat() // all
        ..toggleRepeat() // one
        ..setTrack(a, queue: [a, b]);
      await settle();
      engine.log.clear();

      engine.finish();
      expect(container.read(playerProvider).currentTrack, a);
      expect(engine.log, containsAllInOrder(['seek 0', 'play']));
    });

    test('repeat all goes on to the next, then wraps round to the first', () async {
      final container = makeContainer();
      final player = container.read(playerProvider.notifier);
      player
        ..toggleRepeat()
        ..setTrack(a, queue: [a, b]);
      await settle();

      engine.finish();
      await settle();
      expect(container.read(playerProvider).currentTrack, b);

      engine.finish();
      await settle();
      final state = container.read(playerProvider);
      expect(state.currentTrack, a);
      expect([for (final t in state.queue) t.id], ['b']);
      expect(state.history, isEmpty);
    });
  });

  test('position and length follow the engine, but only once loaded', () async {
    final container = makeContainer();
    container.read(playerProvider.notifier).setTrack(a);
    // Still loading: the previous track's ticks are ignored.
    engine.tick(const Duration(seconds: 50));
    expect(container.read(playerProvider).position, Duration.zero);

    await settle();
    engine.tick(const Duration(seconds: 12));
    expect(container.read(playerProvider).position, const Duration(seconds: 12));
    expect(container.read(playerProvider).progress, closeTo(12 / 200, 0.001));
  });

  test('stop rewinds and pauses but keeps the track', () async {
    final container = makeContainer();
    final player = container.read(playerProvider.notifier);
    player.setTrack(a);
    await settle();
    engine.tick(const Duration(seconds: 30));

    player.stop();
    final state = container.read(playerProvider);
    expect(state.isPlaying, isFalse);
    expect(state.position, Duration.zero);
    expect(state.currentTrack, a);
  });

  test('clearTrack unloads, and can drop a deleted track from the queue', () async {
    final container = makeContainer();
    final player = container.read(playerProvider.notifier);
    player.setTrack(a, queue: [a, b, c]);
    await settle();

    player.clearTrack(removeId: 'b');
    final state = container.read(playerProvider);
    expect(state.currentTrack, isNull);
    expect(state.isPlaying, isFalse);
    expect([for (final t in state.queue) t.id], ['c']);
  });

  group('queue', () {
    test('add, play next, remove and clear', () async {
      final container = makeContainer();
      final player = container.read(playerProvider.notifier);
      player.setTrack(a);
      await settle();

      player
        ..addToQueue(b)
        ..playTrackNext(c);
      expect([for (final t in container.read(playerProvider).queue) t.id], ['c', 'b']);

      player.removeFromQueue(0);
      expect([for (final t in container.read(playerProvider).queue) t.id], ['b']);
      player.removeFromQueue(9); // out of range: ignored
      expect(container.read(playerProvider).queue, hasLength(1));

      player.clearQueue();
      expect(container.read(playerProvider).queue, isEmpty);
    });

    test('play next with nothing playing starts it', () async {
      final container = makeContainer();
      container.read(playerProvider.notifier).playTrackNext(a);
      await settle();
      expect(container.read(playerProvider).currentTrack, a);
    });

    test('reorder moves a row to its place in the finished list', () async {
      final container = makeContainer();
      final player = container.read(playerProvider.notifier);
      player.setTrack(a, queue: [a, b, c, track('d')]);
      await settle();
      // Queue is b, c, d.

      player.reorderQueue(0, 2);
      expect([for (final t in container.read(playerProvider).queue) t.id], ['c', 'd', 'b']);
      player.reorderQueue(2, 0);
      expect([for (final t in container.read(playerProvider).queue) t.id], ['b', 'c', 'd']);
    });
  });

  group('shuffle', () {
    test('unshuffled, the next track is the head of the queue', () async {
      final container = makeContainer(random: 0.99);
      final player = container.read(playerProvider.notifier);
      player.setTrack(a, queue: [a, b, c]);
      await settle();

      player.playNext();
      expect(container.read(playerProvider).currentTrack, b);
    });

    test('liked tracks weigh three times as much', () async {
      // Weights 1, 1, 3 (c is liked): a roll near the top lands on c.
      final container = makeContainer(liked: {'c'}, random: 0.99);
      final player = container.read(playerProvider.notifier);
      player
        ..toggleShuffle()
        ..setTrack(track('x'), queue: [track('x'), a, b, c]);
      await settle();

      player.playNext();
      expect(container.read(playerProvider).currentTrack, c);
    });

    test('a low roll picks the first', () async {
      final container = makeContainer(liked: {'c'}, random: 0);
      final player = container.read(playerProvider.notifier);
      player
        ..toggleShuffle()
        ..setTrack(track('x'), queue: [track('x'), a, b, c]);
      await settle();

      player.playNext();
      expect(container.read(playerProvider).currentTrack, a);
    });
  });

  test('repeat cycles off, all, one, off', () {
    final container = makeContainer();
    final player = container.read(playerProvider.notifier);
    final seen = <PlayerRepeat>[];
    for (var i = 0; i < 3; i++) {
      player.toggleRepeat();
      seen.add(container.read(playerProvider).repeatMode);
    }
    expect(seen, [PlayerRepeat.all, PlayerRepeat.one, PlayerRepeat.off]);
  });
}
