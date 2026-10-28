import 'dart:async';
import 'dart:convert';

import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/features/collab/data/music_models.dart';
import 'package:chumme/features/collab/data/music_repository.dart';
import 'package:chumme/features/collab/providers/liked_songs.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  late FakeMusicRepository repo;

  /// [store] carries the saved list from one container (one run) to the next.
  ProviderContainer makeContainer({LikedSongsStore? store, AppUser? user = _me}) {
    repo = FakeMusicRepository();
    final container = ProviderContainer(
      overrides: [
        musicRepositoryProvider.overrideWithValue(repo),
        likedSongsStoreProvider.overrideWithValue(store ?? InMemoryLikedSongsStore()),
        _signedIn.overrideWith(() => _SignedIn(user)),
        currentUserProvider.overrideWith((ref) => ref.watch(_signedIn)),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  final a = track('a', title: 'Alpha', seconds: 180);
  final b = track('b');

  Future<void> settle() => pumpEventQueue();

  List<String> ids(ProviderContainer c) => [for (final t in c.read(likedSongsProvider)) t.id];

  test('a like is saved and comes back on the next run, before the server answers', () async {
    final store = InMemoryLikedSongsStore();
    final first = makeContainer(store: store);
    first.read(likedSongsProvider);
    await settle();
    await first.read(likedSongsProvider.notifier).toggle(a);
    await settle();
    first.dispose();

    final second = makeContainer(store: store);
    final server = Completer<List<Track>>();
    repo.onLiked = () => server.future;
    second.read(likedSongsProvider);
    await settle();

    expect(second.read(likedSongsProvider), [a]);
    final restored = second.read(likedSongsProvider).single;
    expect(restored.title, 'Alpha');
    expect(restored.durationSeconds, 180);
    server.complete([a]);
  });

  test("the server's list replaces the saved one, and is saved", () async {
    final store = InMemoryLikedSongsStore();
    final first = makeContainer(store: store);
    repo.onLiked = () async => [a];
    first.read(likedSongsProvider);
    await settle();
    first.dispose();

    final second = makeContainer(store: store);
    // Unliked on another device; liked b.
    repo.onLiked = () async => [b];
    second.read(likedSongsProvider);
    await settle();

    expect(ids(second), ['b']);
    expect((jsonDecode(store.saved!) as Map)['tracks'], [b.toStoredJson()]);
  });

  test("a liked song keeps its details when the server's copy is thinner", () async {
    final container = makeContainer();
    final server = Completer<List<Track>>();
    repo.onLiked = () => server.future;
    container.read(likedSongsProvider);
    await settle();
    await container.read(likedSongsProvider.notifier).toggle(a);

    server.complete([track('a', title: 'Unknown'), b]);
    await settle();

    expect(ids(container), ['a', 'b']);
    expect(container.read(likedSongsProvider).first.title, 'Alpha');
  });

  test('the saved list stays when the server cannot be reached', () async {
    final store = InMemoryLikedSongsStore();
    final first = makeContainer(store: store);
    repo.onLiked = () async => [a, b];
    first.read(likedSongsProvider);
    await settle();
    first.dispose();

    final second = makeContainer(store: store);
    repo.onLiked = () async => throw StateError('offline');
    second.read(likedSongsProvider);
    await settle();

    expect(ids(second), ['a', 'b']);
  });

  test('opening the app with nothing new writes nothing', () async {
    final store = InMemoryLikedSongsStore();
    final first = makeContainer(store: store);
    repo.onLiked = () async => [a];
    first.read(likedSongsProvider);
    await settle();
    first.dispose();
    final writes = store.writes;

    final second = makeContainer(store: store);
    repo.onLiked = () async => [a];
    second.read(likedSongsProvider);
    await settle();

    expect(store.writes, writes);
  });

  test("another account doesn't get the saved list, or wipe it", () async {
    final store = InMemoryLikedSongsStore();
    final first = makeContainer(store: store);
    repo.onLiked = () async => [a];
    first.read(likedSongsProvider);
    await settle();
    first.dispose();
    final saved = store.saved;

    final second = makeContainer(store: store, user: _other);
    repo.onLiked = () async => throw StateError('offline');
    second.read(likedSongsProvider);
    await settle();

    expect(second.read(likedSongsProvider), isEmpty);
    expect(store.saved, saved);
  });

  test('signing out empties the list; signing back in restores it', () async {
    final store = InMemoryLikedSongsStore();
    final container = makeContainer(store: store);
    repo.onLiked = () async => [a];
    container.read(likedSongsProvider);
    await settle();

    container.read(_signedIn.notifier).set(null);
    container.read(likedSongsProvider);
    await settle();
    expect(container.read(likedSongsProvider), isEmpty);

    repo.onLiked = () async => throw StateError('offline');
    container.read(_signedIn.notifier).set(_me);
    container.read(likedSongsProvider);
    await settle();
    expect(ids(container), ['a']);
  });

  test('a like made while the saved list loads is kept and saved', () async {
    final saved = Completer<String?>();
    final store = _SlowStore(saved.future);
    final container = makeContainer(store: store);
    final server = Completer<List<Track>>();
    repo.onLiked = () => server.future;
    container.read(likedSongsProvider);
    await settle();

    await container.read(likedSongsProvider.notifier).toggle(b);
    saved.complete(
      jsonEncode({
        'userId': 'me',
        'tracks': [a.toStoredJson()],
      }),
    );
    await settle();

    expect(ids(container), ['b']);
    expect((jsonDecode(store.written!) as Map)['tracks'], [b.toStoredJson()]);
    server.complete([b]);
  });

  test('a list from the server for the last account is dropped', () async {
    final container = makeContainer();
    final server = Completer<List<Track>>();
    repo.onLiked = () => server.future;
    container.read(likedSongsProvider);
    await settle();

    container.read(_signedIn.notifier).set(_other);
    container.read(likedSongsProvider);
    repo.onLiked = () async => const [];
    await settle();
    server.complete([a]);
    await settle();

    expect(container.read(likedSongsProvider), isEmpty);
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

/// Answers the read when the test says so.
class _SlowStore implements LikedSongsStore {
  _SlowStore(this._read);

  final Future<String?> _read;
  String? written;

  @override
  Future<String?> read() => _read;

  @override
  Future<void> write(String liked) async => written = liked;
}
