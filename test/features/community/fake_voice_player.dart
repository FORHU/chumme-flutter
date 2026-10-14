import 'dart:async';

import 'package:chumme/features/community/providers/chat_language_provider.dart';
import 'package:chumme/features/community/providers/voice_playback.dart';

/// Records calls in [log]; [loads] decides how each `load` answers, and
/// [finish] / [tick] play the platform's side.
class FakeVoicePlayer implements VoicePlayer {
  final log = <String>[];
  final _positions = StreamController<Duration>.broadcast(sync: true);
  final _completions = StreamController<void>.broadcast(sync: true);
  Future<Duration?> Function(String url) loads = (_) async => const Duration(seconds: 4);
  bool disposed = false;

  @override
  Future<Duration?> load(String url) {
    log.add('load $url');
    return loads(url);
  }

  @override
  Future<void> play() async => log.add('play');

  @override
  Future<void> pause() async => log.add('pause');

  @override
  Future<void> seek(Duration position) async => log.add('seek ${position.inMilliseconds}');

  @override
  Stream<Duration> get positions => _positions.stream;

  @override
  Stream<void> get completions => _completions.stream;

  @override
  Future<void> dispose() async => disposed = true;

  void tick(Duration position) => _positions.add(position);
  void finish() => _completions.add(null);
}

class InMemoryChatLanguageStorage implements ChatLanguageStorage {
  InMemoryChatLanguageStorage([this.saved]);

  String? saved;

  @override
  Future<String?> read() async => saved;

  @override
  Future<void> write(String code) async => saved = code;
}
