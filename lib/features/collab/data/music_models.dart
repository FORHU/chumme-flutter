import '../../../core/api/json.dart';

/// Sing difficulty, derived from tempo. RN `utils/songDifficulty.ts`.
enum SongDifficulty { easy, medium, hard }

/// Tracks without a BPM fall to [SongDifficulty.medium]: unrated, not average,
/// but a stable placeholder beats a badge that changes while you look at it.
/// Must stay a pure function of the track.
SongDifficulty difficultyFromBpm(num? bpm) {
  if (bpm == null || bpm == 0) return SongDifficulty.medium;
  if (bpm < 100) return SongDifficulty.easy;
  if (bpm > 140) return SongDifficulty.hard;
  return SongDifficulty.medium;
}

/// An image field as a loadable URL. The API sends a string, or a
/// `{ fileUrl | url | imageUrl }` object, and stored URLs can lack a scheme.
/// RN `resolveImageUrl` in `music-player/utils/musicHelpers.ts`.
String? resolveImageUrl(Object? field) {
  final raw = switch (field) {
    final String s => s,
    final Map<Object?, Object?> m => m['fileUrl'] ?? m['url'] ?? m['imageUrl'],
    _ => null,
  };
  if (raw is! String || raw.trim().isEmpty) return null;
  final url = raw.trim();
  return url.startsWith('http') ? url : 'https://$url';
}

/// `125.4` → `2:05`. Empty when the length is unknown, as in RN `formatSeconds`.
String formatSeconds(num? seconds) {
  if (seconds == null || seconds.isNaN || seconds.isInfinite || seconds < 0) return '';
  final total = seconds.floor();
  return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
}

/// A song. One class for RN's `Music` and `MusicRecord`: both are the same
/// payload read through different keys.
class Track {
  const Track({
    required this.id,
    required this.title,
    this.artistId,
    this.artistName,
    this.albumId,
    this.albumName,
    this.albumGenre,
    this.coverUrl,
    this.fileUrl,
    this.durationSeconds,
    this.bpm,
    this.createdAt,
    this.order,
  });

  final String id;
  final String title;
  final String? artistId;
  final String? artistName;
  final String? albumId;
  final String? albumName;
  final String? albumGenre;
  final String? coverUrl;

  /// The audio file, with a scheme. The player prefers the stream URL and
  /// falls back to this.
  final String? fileUrl;

  /// Null when the server has no length on record.
  final double? durationSeconds;
  final num? bpm;
  final DateTime? createdAt;

  /// Position within a playlist, when returned nested under one.
  final int? order;

  String get artistLabel => artistName ?? '';
  SongDifficulty get difficulty => difficultyFromBpm(bpm);

  factory Track.fromJson(Json json) {
    final artist = _map(json['musicArtist']);
    final album = _map(json['musicAlbum']);
    final file = _map(json['musicFile']);

    // First candidate that resolves, not `??`: the API sends '' for a missing
    // image, and `??` would let it shadow a usable one.
    final cover = [
      album?['imageUrl'],
      album?['coverImageUrl'],
      _map(album?['musicArtist'])?['imageUrl'],
      artist?['imageUrl'],
      artist?['avatar'],
      json['thumbnailUrl'],
      json['coverUrl'],
      json['imageUrl'],
    ].map(resolveImageUrl).nonNulls.firstOrNull;

    final rawFile = [
      json['file_url'],
      json['fileUrl'],
      file?['fileUrl'],
      file?['file_url'],
      file?['url'],
      json['audioUrl'],
      json['url'],
    ].whereType<String>().where((s) => s.trim().isNotEmpty).firstOrNull;

    final artistName = _str(artist?['name']) ?? _str(json['artist']);

    return Track(
      id: _str(json['id']) ?? '',
      title: _str(json['title']) ?? 'Unknown',
      artistId: _str(artist?['id']),
      artistName: artistName != null && artistName.isNotEmpty ? artistName : null,
      albumId: _str(album?['id']),
      albumName: _str(album?['album']),
      albumGenre: _str(album?['genre']),
      coverUrl: cover,
      fileUrl: rawFile == null ? null : _withScheme(rawFile.trim()),
      durationSeconds: _positive(json['duration']),
      bpm: json['bpm'] is num ? json['bpm'] as num : null,
      createdAt: DateTime.tryParse(_str(json['createdAt']) ?? ''),
      order: json['order'] is num ? (json['order'] as num).toInt() : null,
    );
  }

  @override
  bool operator ==(Object other) => other is Track && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// Whether a payload is a song rather than some other file (an avatar). Records
/// with no file type are kept, and karaoke is kept unless [allowKaraoke] is
/// off. RN `hasMusicFileType`.
bool isMusicRecord(Json json, {bool allowKaraoke = true}) {
  final file = _map(json['musicFile']);
  final meta = _map(
    json['metaData'] ?? json['meta_data'] ?? file?['metaData'] ?? file?['metadata'],
  );
  final direct =
      json['filetype'] ??
      json['fileType'] ??
      json['file_type'] ??
      file?['filetype'] ??
      file?['fileType'] ??
      file?['file_type'];
  final fromMeta = meta?['filetype'] ?? meta?['fileType'] ?? meta?['file_type'] ?? meta?['type'];
  final value = (direct is String ? direct : (fromMeta is String ? fromMeta : '')).toUpperCase();
  return value == 'MUSIC' || (allowKaraoke && value == 'KARAOKE') || value.isEmpty;
}

/// The same title and artist under different ids: the catalogue holds repeats.
/// The first one wins. RN `dedupeSongs`, minus its "most complete record" pick.
List<Track> dedupeTracks(Iterable<Track> tracks) {
  final seen = <String>{};
  return [
    for (final t in tracks)
      if (seen.add('${t.title.trim().toLowerCase()}||${t.artistLabel.trim().toLowerCase()}')) t,
  ];
}

class Playlist {
  const Playlist({
    required this.id,
    required this.name,
    this.description = '',
    this.coverUrl,
    this.tracks = const [],
  });

  final String id;
  final String name;
  final String description;

  /// Its own artwork; [artworkUrl] falls back to the first track's.
  final String? coverUrl;

  /// In `order`. Empty on the list endpoint for some playlists.
  final List<Track> tracks;

  int get trackCount => tracks.length;
  String? get artworkUrl => coverUrl ?? tracks.map((t) => t.coverUrl).nonNulls.firstOrNull;
  double get totalSeconds => tracks.fold(0, (sum, t) => sum + (t.durationSeconds ?? 0));

  factory Playlist.fromJson(Json json) {
    // The track list is under a different key depending on the endpoint.
    final raw = [
      json['music'],
      json['tracks'],
      json['MusicSubPlaylist'],
      json['subPlaylist'],
      json['songs'],
      json['musics'],
    ].firstWhere((v) => v is List && v.isNotEmpty, orElse: () => const <Object>[]);
    final tracks = (raw as List).whereType<Json>().map(Track.fromJson).toList()
      ..sort((a, b) => (a.order ?? 0).compareTo(b.order ?? 0));

    return Playlist(
      id: _str(json['id']) ?? '',
      name: _str(json['name']) ?? 'Playlist',
      description: _str(json['description']) ?? '',
      coverUrl: resolveImageUrl(json['coverImageUrl']) ?? resolveImageUrl(json['imageUrl']),
      tracks: tracks,
    );
  }
}

class ArtistGroup {
  const ArtistGroup({required this.id, required this.name, this.imageUrl, this.songCount = 0});

  final String id;
  final String name;
  final String? imageUrl;
  final int songCount;

  factory ArtistGroup.fromJson(Json json) => ArtistGroup(
    id: _str(json['id']) ?? '',
    name: _str(json['name']) ?? 'Unknown',
    imageUrl: resolveImageUrl(json['imageUrl']),
    songCount: json['songCount'] is num ? (json['songCount'] as num).toInt() : 0,
  );
}

class AlbumGroup {
  const AlbumGroup({
    required this.id,
    required this.name,
    this.genre,
    this.imageUrl,
    this.artistName,
    this.tracks = const [],
  });

  final String id;
  final String name;
  final String? genre;
  final String? imageUrl;
  final String? artistName;
  final List<Track> tracks;
}

/// Albums, grouped from a list of tracks. Tracks without an album are left out.
List<AlbumGroup> groupAlbums(Iterable<Track> tracks) {
  final byId = <String, List<Track>>{};
  for (final t in tracks) {
    if (t.albumId == null || t.albumName == null) continue;
    byId.putIfAbsent(t.albumId!, () => []).add(t);
  }
  return [
    for (final MapEntry(key: id, value: list) in byId.entries)
      AlbumGroup(
        id: id,
        name: list.first.albumName!,
        genre: list.first.albumGenre,
        imageUrl: list.map((t) => t.coverUrl).nonNulls.firstOrNull,
        artistName: list.first.artistName,
        tracks: list,
      ),
  ];
}

Json? _map(Object? v) => v is Map<String, dynamic> ? v : null;
String? _str(Object? v) => v is String ? v : (v is num ? v.toString() : null);
double? _positive(Object? v) => v is num && v > 0 ? v.toDouble() : null;
String _withScheme(String url) =>
    url.startsWith('http://') || url.startsWith('https://') || url.startsWith('file://')
    ? url
    : 'https://$url';
