import 'package:chumme/features/collab/data/lyrics_alignment.dart';
import 'package:chumme/features/collab/data/lyrics_models.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> record({
  Object? segments,
  String? text,
  Object? duration = 200,
  Object? fileUrl = 'cdn.test/butter.mp3',
  String? language,
}) => {
  'id': 'm1',
  'title': 'Butter',
  'duration': duration,
  'musicArtist': {'id': 'a1', 'name': 'BTS'},
  'musicFile': {
    'fileUrl': fileUrl,
    'metaData': {
      'transcription': {'segments': ?segments, 'text': ?text, 'language': ?language},
    },
  },
};

void main() {
  group('lyricTimeToSeconds', () {
    test('reads numbers, m:ss and plain strings', () {
      expect(lyricTimeToSeconds(12.5), 12.5);
      expect(lyricTimeToSeconds('0:05'), 5);
      expect(lyricTimeToSeconds('1:30.5'), 90.5);
      expect(lyricTimeToSeconds('42.5'), 42.5);
    });

    test('is 0 for anything unreadable', () {
      expect(lyricTimeToSeconds(null), 0);
      expect(lyricTimeToSeconds(''), 0);
      expect(lyricTimeToSeconds('soon'), 0);
    });
  });

  group('parseKaraokeSong', () {
    test('uses the timed segments when there are some', () {
      final song = parseKaraokeSong(
        record(
          segments: [
            {'startTime': '0:05', 'endTime': '0:09', 'text': 'First line'},
            {'start': 12.0, 'text': 'Second line'},
          ],
          // Ignored once there are segments.
          text: 'Something else',
        ),
      );

      expect(song.title, 'Butter');
      expect(song.artist, 'BTS');
      expect(song.lyrics.map((l) => (l.time, l.text)), [
        (5.0, 'First line'),
        (12.0, 'Second line'),
      ]);
      expect(song.needsTiming, isFalse, reason: 'real timings, nothing to work out');
      expect(song.lyricsText, isNull);
    });

    test('spreads plain text evenly over the song, a line each', () {
      final song = parseKaraokeSong(record(text: 'one\n\n  two  \nthree\nfour', duration: 100));

      expect(song.lyrics.map((l) => l.text), ['one', 'two', 'three', 'four']);
      expect(song.lyrics.map((l) => l.time), [0, 25, 50, 75]);
      expect(song.needsTiming, isTrue, reason: 'spread evenly, so a guess');
      expect(song.lyricsText, contains('three'));
    });

    test('assumes three minutes when the length is unknown', () {
      final song = parseKaraokeSong(record(text: 'a\nb', duration: null));
      expect(song.lyrics.map((l) => l.time), [0, 90]);
    });

    test('a song with no lyrics gets one placeholder line', () {
      final song = parseKaraokeSong(record());
      expect(song.lyrics, hasLength(1));
      expect(song.lyrics.single.text, noLyricsText);
      expect(song.needsTiming, isFalse);
    });

    test('puts https:// on a bare audio URL, and keeps one that has a scheme', () {
      expect(parseKaraokeSong(record()).trackUrl, 'https://cdn.test/butter.mp3');
      expect(
        parseKaraokeSong(record(fileUrl: 'http://cdn.test/a.mp3')).trackUrl,
        'http://cdn.test/a.mp3',
      );
    });

    test('a song with no audio cannot be opened', () {
      expect(
        () => parseKaraokeSong(record(fileUrl: null)),
        throwsA(
          isA<KaraokeLoadException>().having(
            (e) => e.message,
            'message',
            'No audio file available for this song',
          ),
        ),
      );
    });
  });

  group('currentLyricIndex', () {
    const lines = [
      LyricLine(time: 5, text: 'a'),
      LyricLine(time: 10, text: 'b'),
      LyricLine(time: 20, text: 'c'),
    ];

    test('is the last line that has started', () {
      expect(currentLyricIndex(lines, 11000), 1);
      expect(currentLyricIndex(lines, 25000), 2);
    });

    test('runs 500ms ahead, so a line is up just before the vocal', () {
      expect(currentLyricIndex(lines, 9400), 0);
      expect(currentLyricIndex(lines, 9500), 1);
    });

    test('sits on the first line before it starts', () {
      expect(currentLyricIndex(lines, 0), 0);
    });

    test('is -1 with no lyrics', () {
      expect(currentLyricIndex(const [], 5000), -1);
    });
  });

  group('alignLyricsToWords', () {
    TimedWord w(String text, double start, double end) =>
        TimedWord(text: text, start: start, end: end);

    test('gives each line the span of its words', () {
      final segments = alignLyricsToWords(
        ['Hello world', 'Goodbye'],
        [w('Hello', 1, 1.5), w('world', 1.5, 2), w('Goodbye', 4, 5)],
      );

      expect(segments.map((s) => (s.startTime, s.endTime, s.text)), [
        (1.0, 2.0, 'Hello world'),
        (4.0, 5.0, 'Goodbye'),
      ]);
    });

    test('repeated lines get successive times, not the first one’s', () {
      final segments = alignLyricsToWords(
        ['La la', 'La la'],
        [w('la', 1, 2), w('la', 2, 3), w('la', 10, 11), w('la', 11, 12)],
      );
      expect(segments.map((s) => s.startTime), [1, 10]);
    });

    test('ignores punctuation and case when counting a line’s words', () {
      final segments = alignLyricsToWords(
        ["Don't — stop!", 'Go'],
        [w("don't", 0, 1), w('stop', 1, 2), w('go', 3, 4)],
      );
      expect(segments.map((s) => s.endTime), [2, 4]);
    });

    test('a blank line holds at the last time', () {
      final segments = alignLyricsToWords(['One', '♪', 'Two'], [w('one', 1, 2), w('two', 5, 6)]);
      expect(segments[1].startTime, 2);
      expect(segments[1].endTime, 2);
      expect(segments[2].startTime, 5);
    });

    test('lines left when the words run out are spread over the rest of the song', () {
      final segments = alignLyricsToWords(
        ['One', 'Two', 'Three'],
        [w('one', 0, 10)],
        durationSec: 40,
      );
      expect(segments.map((s) => s.startTime), [0, 10, 25]);
      expect(segments.last.endTime, 40);
    });

    test('has nothing to align without words or lines', () {
      expect(alignLyricsToWords(const [], [w('a', 0, 1)]), isEmpty);
      expect(alignLyricsToWords(['a'], const []), isEmpty);
    });
  });

  test('parseScribeWords keeps the timed words and drops the spacing', () {
    final words = parseScribeWords({
      'words': [
        {'text': ' Hello ', 'start': 0.5, 'end': 1, 'type': 'word'},
        {'text': ' ', 'start': 1, 'end': 1.2, 'type': 'spacing'},
        {'text': 'untimed', 'type': 'word'},
        {'text': '', 'start': 2, 'end': 3, 'type': 'word'},
        {'text': 'world', 'start': 3, 'end': 4},
      ],
    });
    expect(words.map((w) => w.text), ['Hello', 'world']);
    expect(parseScribeWords(null), isEmpty);
  });
}
