import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/music_models.dart';
import '../data/music_repository.dart';
import 'library_providers.dart';

/// Changes to a playlist's songs that show on screen at once and reach the
/// server after. A change the server refuses is undone on screen and its
/// error rethrown, for the caller to say so.
///
/// Not tied to a screen, so a sheet that closes as soon as you tap Add still
/// has its songs taken off again if they don't save. Once nothing is on its
/// way to the server, the playlist reloads to match what it saved.
final playlistEditsProvider = Provider<PlaylistEdits>(PlaylistEdits.new);

class PlaylistEdits {
  PlaylistEdits(this._ref);

  final Ref _ref;

  /// Edits per playlist still waiting on the server. Reloading while one is
  /// would bring back the order or songs from before it.
  final _pending = <String, int>{};

  /// Appends [tracks], here and in the library's list. One request at a time:
  /// the server numbers them in the order they arrive. If one fails, it and
  /// the ones after it come off again.
  Future<void> add(String playlistId, List<Track> tracks) async {
    if (tracks.isEmpty) return;
    Playlist edit(Playlist p) => p.withTracks([...p.tracks, ...tracks]);
    _editDetail(playlistId, edit);
    _editList(playlistId, edit);

    var added = 0;
    await _send(
      playlistId,
      () async {
        final repo = _ref.read(musicRepositoryProvider);
        for (final track in tracks) {
          await repo.addTrack(playlistId, track.id);
          added++;
        }
      },
      undo: () {
        Playlist undo(Playlist p) {
          final kept = [...p.tracks];
          for (final track in tracks.skip(added).toList().reversed) {
            final at = kept.lastIndexWhere((t) => t.id == track.id);
            if (at != -1) kept.removeAt(at);
          }
          return p.withTracks(kept);
        }

        _editDetail(playlistId, undo);
        _editList(playlistId, undo);
      },
    );
  }

  /// Takes [track] off the playlist's screen, then off the server. A failure
  /// puts it back where it was.
  Future<void> remove(String playlistId, Track track) async {
    var at = -1;
    _editDetail(playlistId, (p) {
      at = p.tracks.indexWhere((t) => t.id == track.id);
      return at == -1 ? p : p.withTracks([...p.tracks]..removeAt(at));
    });

    await _send(
      playlistId,
      () => _ref.read(musicRepositoryProvider).removeTrack(playlistId, track.id),
      undo: () => _editDetail(playlistId, (p) {
        if (at == -1 || p.tracks.any((t) => t.id == track.id)) return p;
        return p.withTracks([...p.tracks]..insert(at.clamp(0, p.tracks.length), track));
      }),
    );
  }

  /// Shows [tracks] as the playlist's order, then saves it. A failure puts
  /// the old order back, unless the list has changed again since.
  Future<void> reorder(String playlistId, List<Track> tracks) async {
    List<Track>? before;
    _editDetail(playlistId, (p) {
      before = p.tracks;
      return p.withTracks(tracks);
    });

    await _send(
      playlistId,
      () => _ref.read(musicRepositoryProvider).reorderTracks(playlistId, [
        for (final t in tracks) t.id,
      ]),
      undo: () => _editDetail(playlistId, (p) {
        final old = before;
        return old != null && identical(p.tracks, tracks) ? p.withTracks(old) : p;
      }),
    );
  }

  /// Undoes a [remove]: adds [track] back, then moves it to [index], where it
  /// was. Rethrows like [add].
  Future<void> restore(String playlistId, Track track, int index) async {
    await add(playlistId, [track]);
    final tracks = [...?_detail(playlistId)?.tracks];
    final at = tracks.lastIndexWhere((t) => t.id == track.id);
    if (at == -1 || at == index) return;
    tracks.insert(index.clamp(0, tracks.length - 1), tracks.removeAt(at));
    await reorder(playlistId, tracks);
  }

  Playlist? _detail(String playlistId) {
    final provider = playlistProvider(playlistId);
    return _ref.exists(provider) ? _ref.read(provider).value : null;
  }

  Future<void> _send(
    String playlistId,
    Future<void> Function() request, {
    required void Function() undo,
  }) async {
    _pending.update(playlistId, (n) => n + 1, ifAbsent: () => 1);
    try {
      await request();
    } on Object {
      undo();
      rethrow;
    } finally {
      final left = _pending.update(playlistId, (n) => n - 1);
      if (left == 0) {
        _pending.remove(playlistId);
        _ref
          ..invalidate(playlistsProvider)
          ..invalidate(playlistProvider(playlistId));
      }
    }
  }

  void _editDetail(String playlistId, Playlist Function(Playlist p) change) {
    final provider = playlistProvider(playlistId);
    if (_ref.exists(provider)) _ref.read(provider.notifier).edit(change);
  }

  void _editList(String playlistId, Playlist Function(Playlist p) change) {
    if (!_ref.exists(playlistsProvider)) return;
    _ref.read(playlistsProvider.notifier).edit(playlistId, change);
  }
}
