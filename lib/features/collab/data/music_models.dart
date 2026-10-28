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

/// What `/music/create` stored from the `meta_data` it was sent (the lyrics,
/// the cover): on the song's audio file, under whichever spelling the endpoint
/// answers with.
Json? songFileMetaData(Json record) {
  final file = record['musicFile'];
  if (file is! Map) return null;
  return [file['metaData'], file['metadata'], file['meta_data']].whereType<Json>().firstOrNull;
}

/// Where in [songFileMetaData] an upload keeps the picture embedded in its
/// audio file. Songs have no cover field of their own on the API.
const songCoverKey = 'coverUrl';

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
    this.releaseDate,
    this.order,
    this.ownerId,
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

  /// The API's `release_date`, as sent. Only Download my data reads it.
  final String? releaseDate;

  /// Position within a playlist, when returned nested under one.
  final int? order;

  /// The user who uploaded it.
  final String? ownerId;

  String get artistLabel => artistName ?? '';
  SongDifficulty get difficulty => difficultyFromBpm(bpm);

  factory Track.fromJson(Json json) {
    final artist = _map(json['musicArtist']);
    final album = _map(json['musicAlbum']);
    final file = _map(json['musicFile']);

    // First candidate that resolves, not `??`: the API sends '' for a missing
    // image, and `??` would let it shadow a usable one. The song's own
    // picture, from its uploaded file, comes before its album's.
    final cover = [
      songFileMetaData(json)?[songCoverKey],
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

    final title = cleanUploadTitle(_str(json['title']) ?? '');
    final recordArtist = [
      _str(artist?['name']),
      _str(json['artist']),
    ].nonNulls.map((s) => s.trim()).where((s) => s.isNotEmpty).firstOrNull;

    // Most uploads have no artist record, only "Artist - Song" as the title.
    final fromTitle = recordArtist == null ? splitArtistTitle(title) : null;

    return Track(
      id: _str(json['id']) ?? '',
      title: fromTitle?.title ?? (title.isEmpty ? 'Unknown' : title),
      artistId: _str(artist?['id']) ?? (fromTitle == null ? null : titleArtistId(fromTitle.artist)),
      artistName: recordArtist ?? fromTitle?.artist,
      albumId: _str(album?['id']),
      albumName: _str(album?['album']),
      albumGenre: _str(album?['genre']),
      coverUrl: cover,
      fileUrl: rawFile == null ? null : _withScheme(rawFile.trim()),
      durationSeconds: _positive(json['duration']),
      bpm: json['bpm'] is num ? json['bpm'] as num : null,
      createdAt: DateTime.tryParse(_str(json['createdAt']) ?? ''),
      releaseDate: _str(json['release_date']),
      order: json['order'] is num ? (json['order'] as num).toInt() : null,
      ownerId: _str(json['ownerId']),
    );
  }

  /// This track with [coverUrl] for its picture.
  Track withCover(String? coverUrl) => Track(
    id: id,
    title: title,
    artistId: artistId,
    artistName: artistName,
    albumId: albumId,
    albumName: albumName,
    albumGenre: albumGenre,
    coverUrl: coverUrl,
    fileUrl: fileUrl,
    durationSeconds: durationSeconds,
    bpm: bpm,
    createdAt: createdAt,
    order: order,
    ownerId: ownerId,
  );

  /// The track as the player saves it between runs. Flat, not the API's
  /// shape: reading it back through [Track.fromJson] would redo the title
  /// clean-up on a title that's already clean.
  Json toStoredJson() => {
    'id': id,
    'title': title,
    'artistId': artistId,
    'artistName': artistName,
    'albumId': albumId,
    'albumName': albumName,
    'albumGenre': albumGenre,
    'coverUrl': coverUrl,
    'fileUrl': fileUrl,
    'durationSeconds': durationSeconds,
    'bpm': bpm,
    'createdAt': createdAt?.toIso8601String(),
    'releaseDate': releaseDate,
    'order': order,
    'ownerId': ownerId,
  };

  /// Reads [toStoredJson] back. Throws on anything else.
  factory Track.fromStoredJson(Json json) => Track(
    id: json['id'] as String,
    title: json['title'] as String,
    artistId: json['artistId'] as String?,
    artistName: json['artistName'] as String?,
    albumId: json['albumId'] as String?,
    albumName: json['albumName'] as String?,
    albumGenre: json['albumGenre'] as String?,
    coverUrl: json['coverUrl'] as String?,
    fileUrl: json['fileUrl'] as String?,
    durationSeconds: (json['durationSeconds'] as num?)?.toDouble(),
    bpm: json['bpm'] as num?,
    createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
    releaseDate: json['releaseDate'] as String?,
    order: (json['order'] as num?)?.toInt(),
    ownerId: json['ownerId'] as String?,
  );

  @override
  bool operator ==(Object other) => other is Track && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// A title as uploaded, without what the download tool and the uploader
/// tacked on: "Sisqo - Incomplete (SPOTISAVER)_065420" → "Sisqo - Incomplete".
String cleanUploadTitle(String raw) => raw
    .replaceAll(RegExp(r'\s*\(SPOTISAVER\)', caseSensitive: false), '')
    .replaceFirst(RegExp(r'_\d{4,}$'), '')
    .replaceAll(RegExp(r'\s{2,}'), ' ')
    .trim();

/// "Sisqo - Incomplete" → artist Sisqo, title Incomplete. Splits at the first
/// spaced dash (`-`, `–` or `—`); null when there's none, or either side would
/// be empty. Unspaced dashes ("Jay-Z", "Spider-Man") are left alone.
({String artist, String title})? splitArtistTitle(String title) {
  final match = RegExp(r'\s+[-–—]\s+').firstMatch(title);
  if (match == null) return null;
  final artist = title.substring(0, match.start).trim();
  final song = title.substring(match.end).trim();
  if (artist.isEmpty || song.isEmpty) return null;
  return (artist: artist, title: song);
}

/// The id an artist taken from a title goes by, so its songs group together
/// (Artists tab, artist page) without a server record. Same name, same id.
String titleArtistId(String name) => 'title:${name.trim().toLowerCase()}';

/// Artists from [tracks] whose artist came from the title, for the ones
/// [server] doesn't already list by name. Most-songs first, then A-Z.
List<ArtistGroup> withTitleArtists(List<ArtistGroup> server, Iterable<Track> tracks) {
  final known = {for (final a in server) a.name.trim().toLowerCase()};
  final byId = <String, List<Track>>{};
  for (final t in tracks) {
    final id = t.artistId;
    if (id == null || !id.startsWith('title:') || t.artistName == null) continue;
    if (known.contains(t.artistName!.trim().toLowerCase())) continue;
    byId.putIfAbsent(id, () => []).add(t);
  }
  final derived =
      [
        for (final MapEntry(key: id, value: list) in byId.entries)
          ArtistGroup(
            id: id,
            name: list.first.artistName!,
            imageUrl: list.map((t) => t.coverUrl).nonNulls.firstOrNull,
            songCount: list.length,
          ),
      ]..sort((a, b) {
        final byCount = b.songCount.compareTo(a.songCount);
        return byCount != 0 ? byCount : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
  return [...server, ...derived];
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

  Playlist withTracks(List<Track> tracks) =>
      Playlist(id: id, name: name, description: description, coverUrl: coverUrl, tracks: tracks);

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
      // `imageUrl` first: it's the one create and edit write.
      coverUrl: resolveImageUrl(json['imageUrl']) ?? resolveImageUrl(json['coverImageUrl']),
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
