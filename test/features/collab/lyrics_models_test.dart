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

  group('parseTimedLyrics', () {
    const pasted =
        '(0:09) Going back to the corner where I first saw you '
        "(0:14) Gonna camp in my sleeping bag, I'm not gonna move "
        '(0:19) Got some words on cardboard, got your picture in my head '
        '(0:24) Saying, if you see this girl, can you tell her where I am? '
        "(0:29) Some try to hand me money, they don't understand (0:33)";

    List<double> starts(TimedLyrics t) => [for (final s in t.segments) s.start];
    List<String> texts(TimedLyrics t) => [for (final s in t.segments) s.text];

    test('reads times inline; a last time with no words is where singing stops', () {
      final t = parseTimedLyrics(pasted)!;
      expect(starts(t), [9, 14, 19, 24, 29, 33]);
      expect([for (final s in t.segments) s.end], [14, 19, 24, 29, 33, null]);
      expect(texts(t).first, 'Going back to the corner where I first saw you');
      expect(texts(t)[3], 'Saying, if you see this girl, can you tell her where I am?');
      expect(texts(t).last, lyricBreakText);
      expect(t.lineCount, 5);
      expect(t.lastTime, 33);
      expect(t.toText().split('\n'), hasLength(6));
    });

    test('a code fence pasted along with the lyrics is not a line', () {
      final t = parseTimedLyrics('```(0:09) Going back (0:14) Gonna camp\n```')!;
      expect(texts(t), ['Going back', 'Gonna camp']);
      expect(starts(t), [9, 14]);
    });

    test('reads one per line, LRC brackets, fractions and hours', () {
      final t = parseTimedLyrics('[00:09.50] First\n[0:12] Second\n(1:02:03) Third')!;
      expect(starts(t), [9.5, 12, 3723]);
      expect(texts(t), ['First', 'Second', 'Third']);
    });

    test('lines without a time share the gap to the next one', () {
      final t = parseTimedLyrics('(0:10) A\nB\n(0:20) C\nD')!;
      expect(starts(t), [10, 15, 20, 23]);
    });

    test('words before the first time start at 0:00', () {
      expect(starts(parseTimedLyrics('Intro\n(0:05) A')!), [0, 5]);
    });

    test('a time with no words mid-song is an instrumental break', () {
      final t = parseTimedLyrics('(0:05) A (0:10) (0:20) B')!;
      expect(texts(t), ['A', lyricBreakText, 'B']);
      expect(starts(t), [5, 10, 20]);
      expect(t.segments[1].end, 20);
    });

    test('plain lyrics, and brackets that are not times, are not timed', () {
      expect(parseTimedLyrics('Going back to the corner\nGonna camp'), isNull);
      expect(parseTimedLyrics('(Chorus) [x2] (0:75)'), isNull);
      expect(parseTimedLyrics(''), isNull);
      expect(parseTimedLyrics('(0:09) (0:14)'), isNull);
    });

    test('a time that goes backwards says which', () {
      expect(
        () => parseTimedLyrics('(0:14) A (0:09) B'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            '(0:09) comes after (0:14). Times have to go forward.',
          ),
        ),
      );
    });

    test('goes up in the shape of the server’s own timed songs', () {
      final json = parseTimedLyrics('(0:05) A (0:10) B (0:12)')!.toTranscription();
      expect(json, {
        // The times stay in the text too, in case only the text is kept.
        'text': '(0:05) A\n(0:10) B\n(0:12)',
        'segments': [
          {'id': 0, 'start': 5.0, 'end': 10.0, 'text': 'A'},
          {'id': 1, 'start': 10.0, 'end': 12.0, 'text': 'B'},
          {'id': 2, 'start': 12.0, 'text': lyricBreakText},
        ],
      });
    });

    test('back to text reads back the same', () {
      final t = parseTimedLyrics(
        '[00:09.50] First (0:14) Second\nSecond and a half (0:20) (1:02:03) Last',
      )!;
      final again = parseTimedLyrics(t.toText())!;
      expect(starts(again), starts(t));
      expect(texts(again), texts(t));
      expect(t.toText().split('\n').first, '(0:09.5) First');
    });

    test('formatLyricTime writes m:ss, with hundredths only when there are some', () {
      expect(formatLyricTime(9), '0:09');
      expect(formatLyricTime(62.5), '1:02.5');
      expect(formatLyricTime(15.25), '0:15.25');
      expect(formatLyricTime(14.999999), '0:15');
      expect(formatLyricTime(3723), '62:03');
      expect(formatLyricTime(-1), '0:00');
    });

    test('editableLyrics shows timed segments with their times, else the text', () {
      expect(
        editableLyrics({
          'text': 'A\nB',
          'segments': [
            {'id': 0, 'start': 5.6, 'end': 8.7, 'text': 'A'},
            {'id': 1, 'start': 8.7, 'end': 11.7, 'text': 'B'},
          ],
        }),
        '(0:05.6) A\n(0:08.7) B',
      );
      expect(editableLyrics({'text': ' Line one\nLine two '}), 'Line one\nLine two');
      expect(editableLyrics(null), '');
    });

    test('karaoke follows times typed into plain text, with nothing to align', () {
      final song = parseKaraokeSong(record(text: pasted));
      expect([for (final l in song.lyrics) l.time], [9, 14, 19, 24, 29, 33]);
      expect(song.lyrics.last.text, lyricBreakText);
      expect(song.lyricsText, isNull);
      expect(song.needsTiming, isFalse);
    });

    test('karaoke spreads text with out-of-order times evenly, as plain lyrics', () {
      final song = parseKaraokeSong(record(text: '(0:14) A\n(0:09) B', duration: 100));
      expect([for (final l in song.lyrics) l.time], [0, 50]);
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
