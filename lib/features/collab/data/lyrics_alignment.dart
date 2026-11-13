import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/logging/logger.dart';
import 'lyrics_models.dart';

/// A lyric line with the time it's sung. RN `AlignedSegment`.
class AlignedSegment {
  const AlignedSegment({required this.startTime, required this.endTime, required this.text});

  final double startTime;
  final double endTime;
  final String text;

  Map<String, Object> toJson() => {'startTime': startTime, 'endTime': endTime, 'text': text};

  static AlignedSegment? fromJson(Object? json) {
    if (json is! Map || json['startTime'] is! num || json['endTime'] is! num) return null;
    return AlignedSegment(
      startTime: (json['startTime'] as num).toDouble(),
      endTime: (json['endTime'] as num).toDouble(),
      text: json['text'] is String ? json['text'] as String : '',
    );
  }
}

/// A word with the second it starts and ends, from speech-to-text.
class TimedWord {
  const TimedWord({required this.text, required this.start, required this.end});

  final String text;
  final double start;
  final double end;
}

final _notWordChar = RegExp(r"[^\p{L}\p{N}']", unicode: true);

String _normalizeToken(String s) => s.toLowerCase().replaceAll(_notWordChar, '');

List<String> _tokenize(String line) =>
    line.split(RegExp(r'\s+')).map(_normalizeToken).where((t) => t.isNotEmpty).toList();

/// Gives each lyric line a start and end by walking the timed word stream in
/// order, using one word per lyric token. The pointer only moves forward, so
/// repeated lines ("Happy birthday to you") get successive times rather than
/// all snapping to the first. If the words run out before the lyrics do, the
/// rest are spread evenly over what's left of the track. Port of RN
/// `alignLyricsToWords`.
List<AlignedSegment> alignLyricsToWords(
  List<String> lines,
  List<TimedWord> words, {
  double? durationSec,
}) {
  if (words.isEmpty || lines.isEmpty) return const [];

  final segments = <AlignedSegment>[];
  var wi = 0;
  var lastEnd = words.first.start;

  for (var li = 0; li < lines.length; li++) {
    // Words exhausted: spread what's left evenly to the end.
    if (wi >= words.length) {
      final remaining = lines.length - li;
      final end = durationSec != null && durationSec > lastEnd ? durationSec : lastEnd + remaining;
      final step = (end - lastEnd) / remaining;
      for (var k = 0; k < remaining; k++) {
        final start = lastEnd + step * k;
        segments.add(AlignedSegment(startTime: start, endTime: start + step, text: lines[li + k]));
      }
      break;
    }

    final tokens = _tokenize(lines[li]);

    // An instrumental or blank line holds at the current time.
    if (tokens.isEmpty) {
      segments.add(AlignedSegment(startTime: lastEnd, endTime: lastEnd, text: lines[li]));
      continue;
    }

    final startTime = words[wi].start;
    final consume = tokens.length < words.length - wi ? tokens.length : words.length - wi;
    final endTime = words[wi + consume - 1].end;
    segments.add(AlignedSegment(startTime: startTime, endTime: endTime, text: lines[li]));
    wi += consume;
    lastEnd = endTime;
  }
  return segments;
}

final lyricsAlignerProvider = Provider<LyricsAligner>(
  (ref) => LyricsAligner(ref.watch(dioProvider)),
);

/// Works out when each line of an uploaded song's plain lyrics is sung. The
/// API transcribes the song's audio with ElevenLabs Scribe, which times every
/// word, and the lyrics are aligned to those words here. Port of RN
/// `services/api/lyricsAlignment.ts`, which called ElevenLabs from the app
/// with a key anyone could read back out of it.
///
/// Uploaded songs hold only `transcription.text`, so without this the lines
/// are spread evenly across the song and never match the singing. The words
/// depend only on the audio, so an edit to the lyrics re-aligns without paying
/// for another transcription. Results are cached per song on the device.
class LyricsAligner {
  LyricsAligner(this._dio);

  final Dio _dio;

  /// Transcribing a whole song takes far longer than an ordinary request, the
  /// first time the API sees it.
  static const _transcribeTimeout = Duration(minutes: 3);

  static const _cachePrefix = '@lyric_timings:v1:';

  /// Drops the timings worked out for [songId], once its lyrics change or it
  /// is deleted: they were aligned from the old text.
  static Future<void> forget(String songId) async {
    try {
      await (await SharedPreferences.getInstance()).remove('$_cachePrefix$songId');
    } on Object {
      // Nothing cached, or nowhere to cache: nothing to drop.
    }
  }

  Future<List<AlignedSegment>?> cached(String songId) async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString('$_cachePrefix$songId');
      if (raw == null) return null;
      final parsed = jsonDecode(raw);
      final list = parsed is Map ? parsed['segments'] : null;
      if (list is! List || list.isEmpty) return null;
      final segments = list.map(AlignedSegment.fromJson).nonNulls.toList();
      return segments.isEmpty ? null : segments;
    } on Object {
      return null;
    }
  }

  Future<void> _cache(String songId, List<AlignedSegment> segments) async {
    try {
      await (await SharedPreferences.getInstance()).setString(
        '$_cachePrefix$songId',
        jsonEncode({'segments': segments.map((s) => s.toJson()).toList()}),
      );
    } on Object {
      // Only costs asking the API again next time.
    }
  }

  /// Timed lines for a song, from the cache if there, else from the API's
  /// word timings. Null on any failure, so the caller keeps what it has.
  Future<List<AlignedSegment>?> syncedSegments({
    required String songId,
    required String lyricText,
    double? durationSec,
    String? languageCode,
  }) async {
    final hit = await cached(songId);
    if (hit != null) return hit;

    final lines = lyricText.split(RegExp(r'\r?\n')).map((l) => l.trim()).where((l) => l.isNotEmpty);
    if (lines.isEmpty) return null;

    try {
      final words = await _wordTimings(songId, languageCode);
      if (words.isEmpty) {
        Log.warn('[lyricsAlignment] The API returned no word timings');
        return null;
      }
      final segments = alignLyricsToWords(lines.toList(), words, durationSec: durationSec);
      if (segments.isEmpty) return null;
      await _cache(songId, segments);
      return segments;
    } on Object catch (e) {
      Log.warn('[lyricsAlignment] Failed to generate timings: $e');
      return null;
    }
  }

  Future<List<TimedWord>> _wordTimings(String songId, String? languageCode) async {
    final res = await guardApi(
      () => _dio.get<Object?>(
        '/api/v1/music/$songId/word-timings',
        queryParameters: {'languageCode': ?languageCode},
        options: Options(receiveTimeout: _transcribeTimeout),
      ),
    );
    return parseScribeWords(unwrapData(res.data));
  }
}

/// Scribe's `words` array holds `{text, start, end, type}`; `type` is `word`
/// for speech and `spacing` for gaps, and only words are wanted. The API
/// passes the array on as Scribe sent it.
List<TimedWord> parseScribeWords(Object? body) {
  final words = body is Map ? body['words'] : null;
  if (words is! List) return const [];
  return [
    for (final w in words.whereType<Map<Object?, Object?>>())
      if (w['type'] != 'spacing' &&
          w['start'] is num &&
          w['end'] is num &&
          '${w['text'] ?? ''}'.trim().isNotEmpty)
        TimedWord(
          text: '${w['text']}'.trim(),
          start: (w['start'] as num).toDouble(),
          end: (w['end'] as num).toDouble(),
        ),
  ];
}

/// The aligned segments as lyric lines.
List<LyricLine> lyricsFromSegments(List<AlignedSegment> segments) => [
  for (final s in segments) LyricLine(time: s.startTime, text: s.text),
];
