import 'package:chumme/features/collab/data/music_models.dart';
import 'package:chumme/features/collab/data/studio_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Track.fromJson', () {
    test('reads the artist, album and the first cover that resolves', () {
      final t = Track.fromJson({
        'id': 's1',
        'title': 'Dynamite',
        'duration': 199,
        'bpm': 114,
        'musicArtist': {'id': 'a1', 'name': 'BTS', 'imageUrl': 'cdn.test/bts.jpg'},
        // An empty album image must not shadow the artist's.
        'musicAlbum': {'id': 'al1', 'album': 'BE', 'genre': 'pop', 'imageUrl': ''},
      });
      expect(t.artistName, 'BTS');
      expect(t.artistId, 'a1');
      expect(t.albumName, 'BE');
      expect(t.coverUrl, 'https://cdn.test/bts.jpg');
      expect(t.durationSeconds, 199);
      expect(t.difficulty, SongDifficulty.medium);
    });

    test("an upload's own cover, kept on its file, comes before the album's", () {
      final t = Track.fromJson({
        'id': 's1',
        'title': 'Dynamite',
        'musicAlbum': {'id': 'al1', 'imageUrl': 'cdn.test/album.jpg'},
        'musicFile': {
          'metaData': {'coverUrl': 'cdn.test/own.jpg'},
        },
      });
      expect(t.coverUrl, 'https://cdn.test/own.jpg');
    });

    test('takes the artist from an "Artist - Song" title when there is no record', () {
      final t = Track.fromJson({'id': 's1', 'title': 'Sisqo - Incomplete (SPOTISAVER)_065420'});
      expect(t.artistName, 'Sisqo');
      expect(t.title, 'Incomplete');
      expect(t.artistId, titleArtistId('sisqo'));

      // A real artist record wins, and the title is kept whole.
      final withRecord = Track.fromJson({
        'id': 's2',
        'title': 'AC - DC',
        'musicArtist': {'id': 'a1', 'name': 'Band'},
      });
      expect(withRecord.artistName, 'Band');
      expect(withRecord.title, 'AC - DC');
    });

    test('leaves titles without a spaced dash whole', () {
      final t = Track.fromJson({'id': 's1', 'title': 'GRANRODEO  Punky Funky Love'});
      expect(t.artistName, isNull);
      expect(t.title, 'GRANRODEO Punky Funky Love');
      expect(splitArtistTitle('Jay-Z Song'), isNull);
      expect(splitArtistTitle(' - Song'), isNull);
      expect(splitArtistTitle('A – B - C'), (artist: 'A', title: 'B - C'));
    });

    test('withTitleArtists adds title artists the server does not list', () {
      final tracks = [
        Track.fromJson({'id': '1', 'title': 'Kiyo - Ikaw Lang_072054'}),
        Track.fromJson({'id': '2', 'title': 'kiyo - Other'}),
        Track.fromJson({'id': '3', 'title': 'BTS - Dynamite'}),
      ];
      final artists = withTitleArtists(const [ArtistGroup(id: 'a1', name: 'BTS')], tracks);
      expect([for (final a in artists) a.name], ['BTS', 'Kiyo']);
      expect(artists.last.songCount, 2);
    });

    test('finds the file under whichever key the endpoint used', () {
      expect(
        Track.fromJson({'id': '1', 'file_url': 'cdn.test/a.mp3'}).fileUrl,
        'https://cdn.test/a.mp3',
      );
      expect(
        Track.fromJson({
          'id': '1',
          'musicFile': {'fileUrl': 'http://cdn.test/b.mp3'},
        }).fileUrl,
        'http://cdn.test/b.mp3',
      );
      expect(Track.fromJson({'id': '1'}).fileUrl, isNull);
    });

    test('falls back to the flat artist name and an unknown title', () {
      final t = Track.fromJson({'id': '1', 'artist': 'Solo'});
      expect(t.artistLabel, 'Solo');
      expect(t.title, 'Unknown');
    });

    test('a zero or missing duration is unknown, not 0:00', () {
      expect(Track.fromJson({'id': '1', 'duration': 0}).durationSeconds, isNull);
      expect(Track.fromJson({'id': '1'}).durationSeconds, isNull);
    });
  });

  test('difficulty comes from tempo and never changes', () {
    expect(difficultyFromBpm(null), SongDifficulty.medium);
    expect(difficultyFromBpm(80), SongDifficulty.easy);
    expect(difficultyFromBpm(120), SongDifficulty.medium);
    expect(difficultyFromBpm(150), SongDifficulty.hard);
  });

  test('formatSeconds', () {
    expect(formatSeconds(125.4), '2:05');
    expect(formatSeconds(0), '0:00');
    expect(formatSeconds(null), '');
    expect(formatSeconds(-3), '');
  });

  group('isMusicRecord', () {
    test('keeps music and untyped records, drops other files', () {
      expect(isMusicRecord({'id': '1'}), isTrue);
      expect(isMusicRecord({'fileType': 'MUSIC'}), isTrue);
      expect(
        isMusicRecord({
          'musicFile': {'fileType': 'AVATAR'},
        }),
        isFalse,
      );
    });

    test('karaoke counts only when allowed', () {
      expect(isMusicRecord({'fileType': 'KARAOKE'}), isTrue);
      expect(isMusicRecord({'fileType': 'KARAOKE'}, allowKaraoke: false), isFalse);
    });
  });

  test('dedupeTracks keeps the first of a title and artist, ignoring case', () {
    final out = dedupeTracks([
      const Track(id: '1', title: 'Song', artistName: 'Band'),
      const Track(id: '2', title: ' song ', artistName: 'BAND'),
      const Track(id: '3', title: 'Song', artistName: 'Other'),
    ]);
    expect([for (final t in out) t.id], ['1', '3']);
  });

  group('Playlist.fromJson', () {
    test('reads tracks from any of the keys the API uses, in order', () {
      final p = Playlist.fromJson({
        'id': 'p1',
        'name': 'Faves',
        'description': 'Mine',
        'imageUrl': '',
        'coverImageUrl': 'cdn.test/p.jpg',
        'MusicSubPlaylist': [
          {'id': 'b', 'title': 'B', 'order': 1},
          {'id': 'a', 'title': 'A', 'order': 0},
        ],
      });
      expect([for (final t in p.tracks) t.id], ['a', 'b']);
      // The empty image doesn't shadow the cover.
      expect(p.coverUrl, 'https://cdn.test/p.jpg');
      expect(p.trackCount, 2);
    });

    test('imageUrl, the one create and edit write, wins over coverImageUrl', () {
      final p = Playlist.fromJson({
        'id': 'p1',
        'name': 'Faves',
        'imageUrl': 'cdn.test/mine.jpg',
        'coverImageUrl': 'cdn.test/other.jpg',
      });
      expect(p.coverUrl, 'https://cdn.test/mine.jpg');
    });

    test('artwork falls back to the first track with a cover', () {
      final p = Playlist.fromJson({
        'id': 'p1',
        'name': 'Faves',
        'tracks': [
          {'id': 'a', 'title': 'A'},
          {'id': 'b', 'title': 'B', 'coverUrl': 'cdn.test/b.jpg'},
        ],
      });
      expect(p.artworkUrl, 'https://cdn.test/b.jpg');
    });

    test('total length adds up the tracks that have one', () {
      final p = Playlist.fromJson({
        'id': 'p',
        'name': 'N',
        'songs': [
          {'id': 'a', 'duration': 60},
          {'id': 'b'},
          {'id': 'c', 'duration': 30},
        ],
      });
      expect(p.totalSeconds, 90);
    });
  });

  test('groupAlbums groups by album id and skips tracks with none', () {
    final albums = groupAlbums([
      const Track(id: '1', title: 'a', albumId: 'x', albumName: 'X', artistName: 'Band'),
      const Track(id: '2', title: 'b', albumId: 'x', albumName: 'X'),
      const Track(id: '3', title: 'c'),
    ]);
    expect(albums, hasLength(1));
    expect(albums.single.tracks, hasLength(2));
    expect(albums.single.artistName, 'Band');
  });

  group('StudioMember.fromJson', () {
    test('reads the nested user', () {
      final m = StudioMember.fromJson({
        'userId': 'u1',
        'role': 'PRODUCER',
        'user': {'id': 'u1', 'username': 'mina', 'avatar': 'cdn.test/m.png'},
      });
      expect(m.id, 'u1');
      expect(m.name, 'mina');
      expect(m.role, StudioRole.producer);
      expect(m.avatarUrl, 'https://cdn.test/m.png');
    });

    test('falls back through the older payload shapes, down to the email', () {
      expect(StudioMember.fromJson({'id': 'u', 'displayName': 'Dee'}).name, 'Dee');
      expect(
        StudioMember.fromJson({
          'userId': 'u',
          'user': {'email': 'sam@x.y'},
        }).name,
        'sam',
      );
      expect(StudioMember.fromJson({'userId': 'u'}).name, 'User');
    });

    test('unknown roles are listeners', () {
      expect(StudioRole.parse('SINGER'), StudioRole.singer);
      expect(StudioRole.parse('admin'), StudioRole.producer);
      expect(StudioRole.parse(null), StudioRole.listener);
    });
  });
}
