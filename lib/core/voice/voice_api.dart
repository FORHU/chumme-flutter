import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../api/api_client.dart';
import '../api/json.dart';

final voiceApiProvider = Provider((ref) => VoiceApi(ref.watch(dioProvider)));

/// ElevenLabs speech, through the API. RN calls ElevenLabs straight from the
/// app (`hooks/useElevenLabsTTS.ts`, `hooks/useScribeV2Realtime.ts`) with a key
/// built into it, which anyone can read back out of an installed app and bill
/// to us. Here the key stays on the server:
///
/// - Text-to-speech: the API makes the speech and sends back the audio. It
///   picks the voice and model, so the app can't be used to run up a bill on
///   another one.
/// - Realtime Scribe: the API hands out a single-use ElevenLabs token, and the
///   app opens the socket to ElevenLabs with it ([realtimeScribeUri]). The
///   audio never goes through the API.
class VoiceApi {
  VoiceApi(this._dio, {Future<Directory> Function()? tempDir})
    : _tempDir = tempDir ?? getTemporaryDirectory;

  final Dio _dio;
  final Future<Directory> Function() _tempDir;

  /// [text] spoken, as an MP3 file in the temp directory for a player to open.
  /// Null when [text] has nothing to say once its markdown is gone. The caller
  /// deletes the file when it's done with it.
  Future<File?> speech(String text) async {
    final spoken = speakableText(text);
    if (spoken.isEmpty) return null;
    final res = await guardApi(
      () => _dio.post<List<int>>(
        '/api/v1/voice/speech',
        data: {'text': spoken},
        options: Options(responseType: ResponseType.bytes, headers: {'Accept': 'audio/mpeg'}),
      ),
    );
    final bytes = res.data;
    if (bytes == null || bytes.isEmpty) {
      throw const FormatException('The API sent no audio');
    }
    final dir = await _tempDir();
    return File('${dir.path}/tts_${DateTime.now().microsecondsSinceEpoch}.mp3')
        .writeAsBytes(Uint8List.fromList(bytes), flush: true);
  }

  /// A fresh token for one realtime Scribe connection. It works once and
  /// lapses after 15 minutes, so fetch one right before each connect rather
  /// than keeping it.
  Future<String> realtimeScribeToken() async {
    final res = await guardApi(() => _dio.post<Object?>('/api/v1/voice/scribe-token'));
    final body = unwrapData(res.data);
    final token = body is Map ? body['token'] : null;
    if (token is! String || token.isEmpty) {
      throw const FormatException('The API sent no Scribe token');
    }
    return token;
  }

  /// The ElevenLabs realtime speech-to-text socket, signed in with [token]
  /// from [realtimeScribeToken] instead of an API key.
  static Uri realtimeScribeUri(String token, {String? languageCode}) => Uri(
    scheme: 'wss',
    host: 'api.elevenlabs.io',
    path: '/v1/speech-to-text/realtime',
    queryParameters: {
      'model_id': 'scribe_v2_realtime',
      'token': token,
      'language_code': ?languageCode,
    },
  );
}

final _image = RegExp(r'!\[.*?\]\(.*?\)');
final _link = RegExp(r'\[([^\]]+)\]\([^)]+\)');
final _emphasis = RegExp(r'[*_~`#]');

/// [text] without its markdown, so images go unsaid, a link is read as its
/// label and no one hears "asterisk". Same rules as RN `useElevenLabsTTS`.
String speakableText(String text) => text
    .replaceAll(_image, '')
    .replaceAllMapped(_link, (m) => m[1]!)
    .replaceAll(_emphasis, '')
    .trim();
