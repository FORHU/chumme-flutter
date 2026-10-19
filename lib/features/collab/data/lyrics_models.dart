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
/// its plain `text`, one line each, spread evenly over the song. With neither
/// there is one [noLyricsText] line.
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
  var lyrics = <LyricLine>[];
  if (segments is List && segments.isNotEmpty) {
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

  final hasTimedSegments = segments is List && segments.isNotEmpty;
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
