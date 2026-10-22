import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/features/collab/data/music_models.dart';
import 'package:chumme/features/collab/data/music_repository.dart';
import 'package:chumme/features/collab/providers/liked_songs.dart';
import 'package:chumme/features/collab/providers/media_controls.dart';
import 'package:chumme/features/collab/providers/player_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  late FakeAudioEngine engine;
  late FakeMusicRepository repo;

  /// [store] carries a saved session from one container (one run) to the next.
  ProviderContainer makeContainer({
    Set<String> liked = const {},
    double random = 0,
    InMemoryPlayerSessionStore? store,
    AppUser? user = _me,
    MediaControls? controls,
  }) {
    engine = FakeAudioEngine();
    repo = FakeMusicRepository();
    final container = ProviderContainer(
      overrides: [
        audioEngineProvider.overrideWithValue(engine),
        musicRepositoryProvider.overrideWithValue(repo),
        likedIdsProvider.overrideWithValue(liked),
        playerRandomProvider.overrideWithValue(FixedRandom(random)),
        playerSessionStoreProvider.overrideWithValue(store ?? InMemoryPlayerSessionStore()),
        playerSaveIntervalProvider.overrideWithValue(Duration.zero),
        mediaControlsProvider.overrideWithValue(controls),
        _signedIn.overrideWith(() => _SignedIn(user)),
        currentUserProvider.overrideWith((ref) => ref.watch(_signedIn)),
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

  group('across restarts', () {
    /// One run: plays [b] from a playlist, reaches [at], then the app closes.
    Future<InMemoryPlayerSessionStore> lastRun(Duration at) async {
      final store = InMemoryPlayerSessionStore();
      final container = makeContainer(store: store);
      final player = container.read(playerProvider.notifier);
      await settle();
      player
        ..setTrack(b, queue: [a, b, c], playlistId: 'p1', playlistName: 'Faves')
        ..toggleShuffle()
        ..toggleRepeat();
      await settle();
      engine.tick(at);
      await settle();
      container.dispose();
      return store;
    }

    test('the queue and place come back paused, without loading', () async {
      final store = await lastRun(const Duration(seconds: 42));

      final container = makeContainer(store: store);
      container.read(playerProvider);
      await settle();

      final state = container.read(playerProvider);
      expect(state.currentTrack, b);
      expect(state.currentTrack!.title, 'Song b');
      expect([for (final t in state.queue) t.id], ['c', 'a']);
      expect(state.position, const Duration(seconds: 42));
      expect(state.isShuffled, isTrue);
      expect(state.repeatMode, PlayerRepeat.all);
      expect(state.activePlaylistName, 'Faves');
      expect(state.isPlaying, isFalse);
      expect(state.isCued, isTrue);
      // No stream request either: that would count a play nobody made.
      expect(engine.log, isEmpty);
    });

    test('playing a restored track loads it and resumes where it was', () async {
      final container = makeContainer(store: await lastRun(const Duration(seconds: 42)));
      final player = container.read(playerProvider.notifier);
      await settle();

      player.togglePlay();
      await settle();

      final state = container.read(playerProvider);
      expect(engine.log, ['pause', 'load https://cdn.test/b.mp3', 'seek 42000', 'play']);
      expect(state.isLoaded, isTrue);
      expect(state.isCued, isFalse);
      expect(state.position, const Duration(seconds: 42));
    });

    test('seeking a restored track moves where it starts', () async {
      final container = makeContainer(store: await lastRun(const Duration(seconds: 42)));
      final player = container.read(playerProvider.notifier);
      await settle();

      player.seekTo(const Duration(seconds: 10));
      expect(engine.log, isEmpty);
      player.togglePlay();
      await settle();

      expect(engine.log, contains('seek 10000'));
      expect(container.read(playerProvider).position, const Duration(seconds: 10));
    });

    test('left at its very end, it starts from the top', () async {
      final container = makeContainer(store: await lastRun(const Duration(milliseconds: 199500)));
      final player = container.read(playerProvider.notifier);
      await settle();

      player.togglePlay();
      await settle();

      expect(engine.log.where((e) => e.startsWith('seek')), isEmpty);
      expect(container.read(playerProvider).position, Duration.zero);
    });

    test("another account doesn't get it, and doesn't erase it", () async {
      final store = await lastRun(const Duration(seconds: 42));
      final saved = store.saved;

      final container = makeContainer(store: store, user: _other);
      container.read(playerProvider);
      await settle();

      expect(container.read(playerProvider).currentTrack, isNull);
      expect(store.saved, saved);
    });

    test('signing out empties the player; signing back in restores it', () async {
      final store = InMemoryPlayerSessionStore();
      final container = makeContainer(store: store);
      container.read(playerProvider.notifier).setTrack(b, queue: [a, b, c]);
      await settle();

      container.read(_signedIn.notifier).set(null);
      await settle();
      expect(container.read(playerProvider).currentTrack, isNull);
      expect(engine.log.last, 'pause');

      container.read(_signedIn.notifier).set(_me);
      // A read flushes the change to the player, as a frame does in the app.
      container.read(playerProvider);
      await settle();
      expect(container.read(playerProvider).currentTrack, b);
      expect(container.read(playerProvider).isCued, isTrue);
    });

    test("a track started while the save is being read isn't replaced", () async {
      final store = await lastRun(const Duration(seconds: 42));

      final container = makeContainer(store: store);
      container.read(playerProvider.notifier).setTrack(c);
      await settle();

      expect(container.read(playerProvider).currentTrack, c);
      expect(container.read(playerProvider).isCued, isFalse);
    });

    test('a save it cannot read is ignored', () async {
      final container = makeContainer(
        store: InMemoryPlayerSessionStore('{"userId": "me", "queue": 7}'),
      );
      container.read(playerProvider);
      await settle();

      expect(container.read(playerProvider).queue, isEmpty);
    });
  });

  group('media controls', () {
    late AudioServiceMediaControls controls;

    ProviderContainer withControls() {
      controls = AudioServiceMediaControls();
      return makeContainer(controls: controls);
    }

    List<MediaAction> buttons() => [
      for (final c in controls.playbackState.value.controls) c.action,
    ];

    test('show the playing track, with next only when something follows', () async {
      final container = withControls();
      final player = container.read(playerProvider.notifier);

      player.setTrack(b, queue: [a, b, c]);
      await settle();

      final item = controls.mediaItem.value!;
      expect((item.id, item.title, item.artist), ('b', 'Song b', 'Artist b'));
      expect(item.duration, const Duration(seconds: 200));
      final playback = controls.playbackState.value;
      expect(playback.playing, isTrue);
      expect(playback.processingState, AudioProcessingState.ready);
      expect(buttons(), [MediaAction.skipToPrevious, MediaAction.pause, MediaAction.skipToNext]);

      player.clearQueue();
      player.togglePlay();
      expect(buttons(), [MediaAction.skipToPrevious, MediaAction.play]);
    });

    test('presses drive the player', () async {
      final container = withControls();
      container.read(playerProvider.notifier).setTrack(a, queue: [a, b]);
      await settle();
      engine.log.clear();

      await controls.pause();
      expect(container.read(playerProvider).isPlaying, isFalse);
      await controls.play();
      expect(container.read(playerProvider).isPlaying, isTrue);
      await controls.seek(const Duration(seconds: 30));
      expect(engine.log, ['pause', 'play', 'seek 30000']);

      await controls.skipToNext();
      expect(container.read(playerProvider).currentTrack, b);
      await controls.skipToPrevious();
      expect(container.read(playerProvider).currentTrack, a);
    });

    test('a swiped-away notification stays gone until something plays', () async {
      final container = withControls();
      final player = container.read(playerProvider.notifier);
      player.setTrack(a);
      await settle();
      await controls.pause();

      await controls.stop();
      expect(controls.playbackState.value.processingState, AudioProcessingState.idle);
      expect(container.read(playerProvider).currentTrack, a);

      player.seekTo(const Duration(seconds: 5));
      expect(controls.playbackState.value.processingState, AudioProcessingState.idle);

      player.togglePlay();
      expect(controls.playbackState.value.processingState, AudioProcessingState.ready);
      expect(controls.playbackState.value.playing, isTrue);
    });

    test('position ticks are left to the platform, but seeks are sent', () async {
      final container = withControls();
      final player = container.read(playerProvider.notifier);
      player.setTrack(a);
      await settle();
      final before = controls.playbackState.value;

      engine.tick(const Duration(milliseconds: 300));
      expect(controls.playbackState.value, same(before));

      player.seekTo(const Duration(minutes: 1));
      expect(controls.playbackState.value.updatePosition, const Duration(minutes: 1));
    });

    test('headphones coming out and calls pause it; ducking and call ends do not', () async {
      final container = withControls();
      final noisy = StreamController<void>(sync: true);
      final interruptions = StreamController<AudioInterruptionEvent>(sync: true);
      addTearDown(noisy.close);
      addTearDown(interruptions.close);
      controls.pauseOn(becomingNoisy: noisy.stream, interruptions: interruptions.stream);
      final player = container.read(playerProvider.notifier);
      player.setTrack(a);
      await settle();
      bool playing() => container.read(playerProvider).isPlaying;

      noisy.add(null);
      expect(playing(), isFalse);

      player.play();
      interruptions.add(AudioInterruptionEvent(true, AudioInterruptionType.duck));
      expect(playing(), isTrue);
      interruptions.add(AudioInterruptionEvent(true, AudioInterruptionType.pause));
      expect(playing(), isFalse);
      interruptions.add(AudioInterruptionEvent(false, AudioInterruptionType.pause));
      expect(playing(), isFalse);
    });

    test('signing out takes them down', () async {
      final container = withControls();
      container.read(playerProvider.notifier).setTrack(a);
      await settle();

      container.read(_signedIn.notifier).set(null);
      container.read(playerProvider);
      await settle();

      expect(controls.playbackState.value.processingState, AudioProcessingState.idle);
    });
  });
}

const _me = AppUser(id: 'me', email: 'me@x.y', username: 'mina', name: 'Mina');
const _other = AppUser(id: 'other', email: 'o@x.y', username: 'otto', name: 'Otto');

/// Who's signed in, changeable mid-test.
final _signedIn = NotifierProvider<_SignedIn, AppUser?>(() => _SignedIn(_me));

class _SignedIn extends Notifier<AppUser?> {
  _SignedIn(this._initial);

  final AppUser? _initial;

  @override
  AppUser? build() => _initial;

  void set(AppUser? user) => state = user;
}
