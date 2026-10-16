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
        'coverImageUrl': '',
        'imageUrl': 'cdn.test/p.jpg',
        'MusicSubPlaylist': [
          {'id': 'b', 'title': 'B', 'order': 1},
          {'id': 'a', 'title': 'A', 'order': 0},
        ],
      });
      expect([for (final t in p.tracks) t.id], ['a', 'b']);
      // The empty cover doesn't shadow the image.
      expect(p.coverUrl, 'https://cdn.test/p.jpg');
      expect(p.trackCount, 2);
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
