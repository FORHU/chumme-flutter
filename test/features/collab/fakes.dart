import 'dart:async';
import 'dart:math';

import 'package:chumme/features/collab/data/music_models.dart';
import 'package:chumme/features/collab/data/music_repository.dart';
import 'package:chumme/features/collab/providers/liked_songs.dart';
import 'package:chumme/features/collab/providers/player_controller.dart';
import 'package:chumme/features/collab/providers/song_durations.dart';
import 'package:dio/dio.dart';

Track track(String id, {String? title, String? artist, String? fileUrl, double? seconds}) => Track(
  id: id,
  title: title ?? 'Song $id',
  artistName: artist ?? 'Artist $id',
  fileUrl: fileUrl ?? 'https://cdn.test/$id.mp3',
  durationSeconds: seconds,
);

/// Records every call in [log]; [loads] decides how each `load` answers, and
/// [finish] / [tick] play the platform's side.
class FakeAudioEngine implements AudioEngine {
  final log = <String>[];
  final _positions = StreamController<Duration>.broadcast(sync: true);
  final _durations = StreamController<Duration?>.broadcast(sync: true);
  final _completions = StreamController<void>.broadcast(sync: true);
  Future<Duration?> Function(String url) loads = (_) async => const Duration(seconds: 200);

  @override
  Future<Duration?> load(String url) {
    log.add('load $url');
    return loads(url);
  }

  @override
  Future<void> play() async => log.add('play');

  @override
  Future<void> pause() async => log.add('pause');

  @override
  Future<void> seek(Duration position) async => log.add('seek ${position.inMilliseconds}');

  @override
  Stream<Duration> get positions => _positions.stream;

  @override
  Stream<Duration?> get durations => _durations.stream;

  @override
  Stream<void> get completions => _completions.stream;

  @override
  Future<void> dispose() async {}

  void tick(Duration position) => _positions.add(position);
  void finish() => _completions.add(null);
}

/// The player's saved session, kept in [saved]. [writes] counts saves.
class InMemoryPlayerSessionStore implements PlayerSessionStore {
  InMemoryPlayerSessionStore([this.saved]);

  String? saved;
  var writes = 0;

  @override
  Future<String?> read() async => saved;

  @override
  Future<void> write(String session) async {
    writes++;
    saved = session;
  }
}

/// Answers [lengths] by URL, null for the rest; [probed] lists what was asked.
class FakeDurationProbe implements DurationProbe {
  final lengths = <String, double>{};
  final probed = <String>[];

  @override
  Future<double?> probe(String url) async {
    probed.add(url);
    return lengths[url];
  }
}

/// The saved liked songs, kept in [saved]. [writes] counts saves.
class InMemoryLikedSongsStore implements LikedSongsStore {
  InMemoryLikedSongsStore([this.saved]);

  String? saved;
  var writes = 0;

  @override
  Future<String?> read() async => saved;

  @override
  Future<void> write(String liked) async {
    writes++;
    saved = liked;
  }
}

/// In-memory [MusicRepository]. Each answer can be swapped per test.
class FakeMusicRepository extends MusicRepository {
  FakeMusicRepository() : super(Dio());

  final calls = <String>[];
  Future<List<Track>> Function() onMusics = () async => const [];
  Future<List<Track>> Function() onLiked = () async => const [];
  Future<String?> Function(String id) onStream = (_) async => null;
  Future<bool> Function(String id, bool wasLiked) onToggleLike = (_, wasLiked) async => !wasLiked;
  final likedIds = <String>{};

  Future<List<Track>> Function() onTrending = () async => const [];
  Future<List<ArtistGroup>> Function() onArtists = () async => const [];
  Future<List<Playlist>> Function() onPlaylists = () async => const [];
  Future<Playlist> Function(String id) onPlaylist = (id) async =>
      Playlist(id: id, name: 'Playlist');
  Future<void> Function(String call) onMutation = (_) async {};
  var _created = 0;

  @override
  Future<List<Track>> musics({
    int? page,
    int? limit,
    String? search,
    String? playlistId,
    bool allowKaraoke = true,
  }) {
    calls.add('musics');
    return onMusics();
  }

  @override
  Future<List<Track>> allMusics({bool allowKaraoke = true, int pageSize = 100, int maxPages = 50}) {
    calls.add('allMusics');
    return onMusics();
  }

  Future<Track> Function(String id) onTrack = (id) async => Track(id: id, title: 'Song $id');

  @override
  Future<Track> track(String id) {
    calls.add('track $id');
    return onTrack(id);
  }

  /// What [createMusic] was sent, in order.
  final created =
      <({String musicFileId, String title, String? lyrics, double? duration, String? coverUrl})>[];

  @override
  Future<Track> createMusic({
    required String musicFileId,
    required String title,
    String? lyrics,
    double? durationSeconds,
    String? coverUrl,
  }) async {
    calls.add('createMusic');
    await onMutation('createMusic');
    created.add((
      musicFileId: musicFileId,
      title: title,
      lyrics: lyrics,
      duration: durationSeconds,
      coverUrl: coverUrl,
    ));
    return Track.fromJson({'id': 'new-${created.length}', 'title': title});
  }

  /// What Edit Lyrics loads, and what each [updateLyrics] saved.
  Future<({String lyrics, double? durationSeconds})> Function(String id) onLyricsForEditing = (
    _,
  ) async => (lyrics: '', durationSeconds: null);
  final savedLyrics = <({String id, String lyrics})>[];
  final deleted = <String>[];

  @override
  Future<({String lyrics, double? durationSeconds})> lyricsForEditing(String id) {
    calls.add('lyricsForEditing');
    return onLyricsForEditing(id);
  }

  @override
  Future<void> updateLyrics(String id, String lyrics) async {
    calls.add('updateLyrics');
    await onMutation('updateLyrics');
    savedLyrics.add((id: id, lyrics: lyrics));
  }

  @override
  Future<void> deleteMusic(String id) async {
    calls.add('deleteMusic');
    await onMutation('deleteMusic');
    deleted.add(id);
  }

  @override
  Future<List<Track>> liked({int limit = 50}) {
    calls.add('liked');
    return onLiked();
  }

  @override
  Future<bool> toggleLike(String musicId) async {
    calls.add('toggleLike $musicId');
    final wasLiked = likedIds.contains(musicId);
    final liked = await onToggleLike(musicId, wasLiked);
    liked ? likedIds.add(musicId) : likedIds.remove(musicId);
    return liked;
  }

  @override
  Future<List<Track>> trending({int limit = 10}) {
    calls.add('trending');
    return onTrending();
  }

  @override
  Future<List<ArtistGroup>> artistsWithMusic() {
    calls.add('artists');
    return onArtists();
  }

  @override
  Future<List<Playlist>> playlists() {
    calls.add('playlists');
    return onPlaylists();
  }

  @override
  Future<Playlist> playlist(String id) {
    calls.add('playlist $id');
    return onPlaylist(id);
  }

  @override
  Future<Playlist> createPlaylist({
    required String name,
    String? description,
    bool? isPublic,
    String? imageUrl,
  }) async {
    calls.add('create $name | $description | public=$isPublic${_image(imageUrl)}');
    await onMutation('create');
    return Playlist(id: 'new${++_created}', name: name, description: description ?? '');
  }

  @override
  Future<void> updatePlaylist(
    String id, {
    String? name,
    String? description,
    String? imageUrl,
  }) async {
    calls.add('update $id $name | $description${_image(imageUrl)}');
    await onMutation('update');
  }

  /// A cover in a call's line, left out when there's none.
  static String _image(String? imageUrl) => imageUrl == null ? '' : ' | image=$imageUrl';

  @override
  Future<void> deletePlaylist(String id) async {
    calls.add('delete $id');
    await onMutation('delete');
  }

  @override
  Future<void> addTrack(String playlistId, String musicId) async {
    calls.add('add $playlistId $musicId');
    await onMutation('add');
  }

  @override
  Future<void> removeTrack(String playlistId, String musicId) async {
    calls.add('remove $playlistId $musicId');
    await onMutation('remove');
  }

  @override
  Future<void> reorderTracks(String playlistId, List<String> musicIds) async {
    calls.add('reorder $playlistId ${musicIds.join(',')}');
    await onMutation('reorder');
  }

  @override
  Future<String?> streamUrl(String musicId) {
    calls.add('stream $musicId');
    return onStream(musicId);
  }
}

/// A [Random] that answers [value] every time, so weighted shuffles are
/// repeatable.
class FixedRandom implements Random {
  FixedRandom(this.value);

  final double value;

  @override
  double nextDouble() => value;

  @override
  bool nextBool() => value >= 0.5;

  @override
  int nextInt(int max) => (value * max).floor().clamp(0, max - 1);
}
