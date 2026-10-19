import '../../../core/api/json.dart';
import 'music_models.dart';

/// One line of a song's lyrics, [time] seconds into the track. RN
/// `LyricLine` in `crowdsinging-record/types/lyricsRecording.ts`.
class LyricLine {
  const LyricLine({required this.time, required this.text});

  final double time;
  final String text;
}

/// The line shown when a song has no lyrics at all. The karaoke screen keeps
/// it as a lyric rather than showing its "no lyrics" view, as RN does.
const noLyricsText = '♪ No lyrics available';

/// The line shown where timed lyrics say the singing stops: an instrumental
/// break, or the end. Stored as a segment like any other, so every app (RN
/// too) counts the same lines.
const lyricBreakText = '♪';

/// One timed lyric line as stored in `transcription.segments`.
typedef LyricSegment = ({double start, double? end, String text});

/// Lyrics typed with their times. See [parseTimedLyrics].
class TimedLyrics {
  const TimedLyrics(this.segments);

  /// In order. A [lyricBreakText] segment marks where singing stops.
  final List<LyricSegment> segments;

  /// Timed lines as stored in a transcription's `segments`, read with
  /// `start` or `startTime` as [parseKaraokeSong] does.
  factory TimedLyrics.fromSegments(List<Object?> segments) {
    double? time(Object? v) => v == null ? null : lyricTimeToSeconds(v);
    return TimedLyrics([
      for (final s in segments.whereType<Map<String, dynamic>>())
        (
          start: time(s['startTime'] ?? s['start']) ?? 0,
          end: time(s['endTime'] ?? s['end']),
          text: s['text'] is String ? (s['text'] as String).trim() : '',
        ),
    ]);
  }

  int get lineCount => segments.where((s) => s.text != lyricBreakText).length;

  /// When the last line stops being sung: the final time typed.
  double get lastTime => segments.isEmpty ? 0 : (segments.last.end ?? segments.last.start);

  /// Back to how it's typed, one line each: `(0:09) Going back…`, with a
  /// break as its time alone. [parseTimedLyrics] reads it back the same.
  String toText() => [
    for (final s in segments)
      s.text == lyricBreakText || s.text.isEmpty
          ? '(${formatLyricTime(s.start)})'
          : '(${formatLyricTime(s.start)}) ${s.text}',
  ].join('\n');

  /// `transcription` as `/music/create` stores it: `segments` in the shape the
  /// server's own timed songs have (`{ id, start, end, text }`), which RN
  /// reads too. The `text` keeps the times, so karaoke still follows them if
  /// the server keeps only the text.
  Json toTranscription() => {
    'text': toText(),
    'segments': [
      for (final (i, s) in segments.indexed)
        {'id': i, 'start': s.start, 'end': ?s.end, 'text': s.text},
    ],
  };
}

/// `9` → `0:09`, `62.5` → `1:02.5`: a time as typed in lyrics, to the
/// hundredth, without trailing zeros.
String formatLyricTime(double seconds) {
  final hundredths = seconds <= 0 ? 0 : (seconds * 100).round();
  final whole = '${hundredths ~/ 6000}:${(hundredths % 6000 ~/ 100).toString().padLeft(2, '0')}';
  final fraction = hundredths % 100;
  if (fraction == 0) return whole;
  return '$whole.${fraction.toString().padLeft(2, '0').replaceFirst(RegExp(r'0$'), '')}';
}

/// A song's lyrics as the editor shows them: timed lines with their times,
/// else the text as stored. Empty when there are none.
String editableLyrics(Json? transcription) {
  final segments = transcription?['segments'];
  if (segments is List && segments.isNotEmpty) {
    return TimedLyrics.fromSegments(segments).toText();
  }
  final text = transcription?['text'];
  return text is String ? text.trim() : '';
}

/// A line that's only backticks: a code fence that came along with lyrics
/// copied from a chat or a notes app.
final _codeFence = RegExp(r'^`+$');

/// `(0:09)`, `[0:09]`, `(1:02.5)`, LRC's `[00:09.50]`, and `(1:02:03)`.
final _lyricTimestamp = RegExp(
  r'[(\[]\s*(?:(\d{1,2}):)?(\d{1,3}):([0-5]\d(?:[.,]\d{1,3})?)\s*[)\]]',
);

/// How long each line after the last time gets, when there's more than one
/// and nothing says when singing stops.
const _untimedLineSeconds = 3.0;

/// Reads lyrics typed with timestamps, each time before the words sung from
/// then on:
///
/// ```text
/// (0:09) Going back to the corner (0:14) Gonna camp in my sleeping bag (0:19)
/// ```
///
/// Inline like that, or one per line. A time with no words after it (the
/// trailing `(0:19)`) is where singing stops; a [lyricBreakText] line shows
/// from there. Lines between two times without one of their own share the
/// gap evenly. Words before the first time start at 0:00.
///
/// Null when there are no timestamps, or no words between them: plain
/// lyrics, spread evenly as before.
/// Throws [FormatException] with a message for the user when a time goes
/// backwards.
TimedLyrics? parseTimedLyrics(String input) {
  final marks = _lyricTimestamp.allMatches(input).toList();
  if (marks.isEmpty) return null;

  double seconds(RegExpMatch m) =>
      (int.tryParse(m[1] ?? '') ?? 0) * 3600 +
      int.parse(m[2]!) * 60 +
      double.parse(m[3]!.replaceFirst(',', '.'));
  List<String> linesOf(String text) => text
      .split(RegExp(r'\r?\n'))
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty && !_codeFence.hasMatch(l))
      .toList();

  // Each time, with the words up to the next one.
  final chunks = <({double time, List<String> lines})>[
    if (linesOf(input.substring(0, marks.first.start)) case final lead when lead.isNotEmpty)
      (time: 0, lines: lead),
    for (final (i, m) in marks.indexed)
      (
        time: seconds(m),
        lines: linesOf(input.substring(m.end, i + 1 < marks.length ? marks[i + 1].start : null)),
      ),
  ];

  for (var i = 1; i < marks.length; i++) {
    if (seconds(marks[i]) < seconds(marks[i - 1])) {
      throw FormatException(
        '${marks[i][0]} comes after ${marks[i - 1][0]}. Times have to go forward.',
      );
    }
  }

  final segments = <LyricSegment>[];
  for (final (i, chunk) in chunks.indexed) {
    final next = i + 1 < chunks.length ? chunks[i + 1].time : null;
    if (chunk.lines.isEmpty) {
      // Singing stops here. Two stops in a row, or a stop at 0:00, add nothing.
      if (segments.isNotEmpty && segments.last.text != lyricBreakText) {
        segments.add((start: chunk.time, end: next, text: lyricBreakText));
      }
      continue;
    }
    final step = next != null && next > chunk.time
        ? (next - chunk.time) / chunk.lines.length
        : (next == null ? _untimedLineSeconds : 0.0);
    for (final (k, line) in chunk.lines.indexed) {
      segments.add((start: chunk.time + step * k, end: null, text: line));
    }
  }

  // Times and nothing to sing: not lyrics to time.
  if (segments.isEmpty) return null;

  // A line lasts until the next one starts. The last has no end unless a stop
  // was typed after it.
  return TimedLyrics([
    for (final (i, s) in segments.indexed)
      (
        start: s.start,
        end: s.end ?? (i + 1 < segments.length ? segments[i + 1].start : null),
        text: s.text,
      ),
  ]);
}

/// A song as the karaoke screen needs it: the audio to play and the lyrics to
/// follow. Built from `GET /api/v1/music/:id` (RN `MusicRecord`).
class KaraokeSong {
  const KaraokeSong({
    required this.id,
    required this.title,
    required this.artist,
    required this.trackUrl,
    required this.lyrics,
    this.coverUrl,
    this.durationSeconds,
    this.lyricsText,
    this.language,
  });

  final String id;
  final String title;
  final String artist;
  final String? coverUrl;
  final String trackUrl;
  final double? durationSeconds;
  final List<LyricLine> lyrics;

  /// The plain lyric text, when the server holds no per-line timings. Songs
  /// that were uploaded have only this, so [lyrics] is spread evenly across
  /// the track until the timings are worked out.
  final String? lyricsText;
  final String? language;

  /// The lyrics are placeholders that don't line up with the vocal, and the
  /// text to align them from is known. RN `needsTiming`.
  bool get needsTiming =>
      lyricsText != null &&
      lyricsText!.trim().isNotEmpty &&
      lyrics.isNotEmpty &&
      lyrics.first.text != noLyricsText;

  KaraokeSong withLyrics(List<LyricLine> lyrics) => KaraokeSong(
    id: id,
    title: title,
    artist: artist,
    coverUrl: coverUrl,
    trackUrl: trackUrl,
    durationSeconds: durationSeconds,
    lyrics: lyrics,
    lyricsText: lyricsText,
    language: language,
  );
}

/// Why a song couldn't be opened. [message] is shown on the error view.
class KaraokeLoadException implements Exception {
  const KaraokeLoadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// `0:05` or `1:30.5` or `42.5` → seconds. RN `timeToSeconds` in
/// `useLyricsSessionEffects.ts`.
double lyricTimeToSeconds(Object? time) {
  if (time is num) return time.toDouble();
  if (time is! String || time.isEmpty) return 0;
  final parts = time.split(':');
  if (parts.length == 2) {
    return (int.tryParse(parts[0]) ?? 0) * 60 + (double.tryParse(parts[1]) ?? 0);
  }
  return double.tryParse(time) ?? 0;
}

/// Reads a music record into a [KaraokeSong]. RN's loader in
/// `useLyricsSessionEffects.ts` (`getLyricsFromMusic` + `getAudioUrl`).
///
/// Lyrics come from the transcription's timed `segments`; failing that, from
/// its plain `text`: at the times typed into it (see [parseTimedLyrics]), else
/// one line each, spread evenly over the song. With neither there is one
/// [noLyricsText] line.
///
/// Throws [KaraokeLoadException] when the record has no audio file.
KaraokeSong parseKaraokeSong(Json record) {
  final track = Track.fromJson(record);
  final file = record['musicFile'] is Map<String, dynamic>
      ? record['musicFile'] as Json
      : const <String, dynamic>{};

  final rawUrl = file['fileUrl'];
  if (rawUrl is! String || rawUrl.trim().isEmpty) {
    throw const KaraokeLoadException('No audio file available for this song');
  }
  final audioUrl = rawUrl.startsWith('http://') || rawUrl.startsWith('https://')
      ? rawUrl
      : 'https://$rawUrl';

  final meta = [
    file['metaData'],
    file['metadata'],
    file['meta_data'],
  ].whereType<Map<String, dynamic>>().firstOrNull;
  final transcription = meta?['transcription'] is Map<String, dynamic>
      ? meta!['transcription'] as Json
      : null;

  final durationSeconds = record['duration'] is num && (record['duration'] as num) > 0
      ? (record['duration'] as num).toDouble()
      : null;
  final text = transcription?['text'] is String ? transcription!['text'] as String : null;

  final segments = transcription?['segments'];
  // Plain text that carries its own times, "(0:09) Going back…": uploaded
  // through RN, which sends lyrics as typed. Ours arrive as segments.
  TimedLyrics? typed;
  try {
    typed = segments is List && segments.isNotEmpty ? null : parseTimedLyrics(text ?? '');
  } on FormatException {
    // Out of order: spread evenly, as plain lyrics.
  }

  var lyrics = <LyricLine>[];
  if (typed != null) {
    lyrics = [for (final s in typed.segments) LyricLine(time: s.start, text: s.text)];
  } else if (segments is List && segments.isNotEmpty) {
    lyrics = [
      for (final seg in segments.whereType<Map<String, dynamic>>())
        LyricLine(
          time: lyricTimeToSeconds(seg['startTime'] ?? seg['start']),
          text: seg['text'] is String ? seg['text'] as String : '',
        ),
    ];
  } else if (text != null && text.isNotEmpty) {
    final lines = text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    if (lines.isNotEmpty) {
      final total =
          durationSeconds ??
          (transcription?['duration'] is num && (transcription!['duration'] as num) > 0
              ? (transcription['duration'] as num).toDouble()
              : 180.0);
      final perLine = total / lines.length;
      lyrics = [for (final (i, line) in lines.indexed) LyricLine(time: i * perLine, text: line)];
    }
  }
  if (lyrics.isEmpty) lyrics = const [LyricLine(time: 0, text: noLyricsText)];

  final hasTimedSegments = typed != null || (segments is List && segments.isNotEmpty);
  return KaraokeSong(
    id: track.id,
    title: track.title,
    artist: track.artistName ?? 'Unknown Artist',
    coverUrl: track.coverUrl,
    trackUrl: audioUrl,
    durationSeconds: durationSeconds,
    lyrics: lyrics,
    lyricsText: hasTimedSegments ? null : text,
    language: transcription?['language'] is String ? transcription!['language'] as String : null,
  );
}

/// The line the singer is on at [positionMs]: the last one that has started,
/// with a 500ms head start so a line is up just before the vocal reaches it.
/// Before the first line, the first. RN `SyncedLyricsPlayer`.
int currentLyricIndex(List<LyricLine> lyrics, int positionMs) {
  if (lyrics.isEmpty) return -1;
  final seconds = (positionMs + lyricLeadMs) / 1000;
  if (seconds < lyrics.first.time) return 0;
  for (var i = 0; i < lyrics.length; i++) {
    final next = i + 1 < lyrics.length ? lyrics[i + 1] : null;
    if (seconds >= lyrics[i].time && (next == null || seconds < next.time)) return i;
  }
  return -1;
}

/// RN's `position + 500` pre-roll.
const lyricLeadMs = 500;
