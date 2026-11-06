import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/core/files/file_upload_repository.dart';
import 'package:chumme/features/collab/data/lyrics_alignment.dart';
import 'package:chumme/features/collab/data/lyrics_models.dart';
import 'package:chumme/features/collab/data/music_repository.dart';
import 'package:chumme/features/collab/data/studio_repository.dart';
import 'package:chumme/features/collab/providers/karaoke_controller.dart';
import 'package:chumme/features/collab/providers/liked_songs.dart';
import 'package:chumme/features/collab/providers/player_controller.dart';
import 'package:chumme/features/community/data/community_socket.dart';
import 'package:chumme/features/community/providers/voice_recording.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../community/fake_room_socket.dart';
import '../community/fake_voice_recorder.dart';
import 'fakes.dart';

/// Never times the lyrics, so a song keeps the lines it loaded with.
class NoTimingsAligner extends LyricsAligner {
  NoTimingsAligner() : super(Dio());

  @override
  Future<List<AlignedSegment>?> syncedSegments({
    required String songId,
    required String lyricText,
    double? durationSec,
    String? languageCode,
  }) async => null;
}

class FakeKaraokeStudioRepository extends StudioRepository {
  FakeKaraokeStudioRepository() : super(Dio());

  final calls = <String>[];
  int? chunkCount = 2;
  Object? saveFailure;
  String? previewUrl;

  @override
  Future<void> startRecording(String studioId, {String? musicId}) async =>
      calls.add('start-recording $studioId $musicId');

  @override
  Future<void> stopRecording(String studioId) async => calls.add('stop-recording $studioId');

  @override
  Future<SaveJob> saveRecording(String studioId, String musicId, {int? duration}) async {
    calls.add('save-recording $studioId $musicId $duration');
    if (saveFailure != null) throw saveFailure!;
    return SaveJob(chunkCount: chunkCount);
  }

  @override
  Future<String?> previewRecording(String studioId, String musicId) async {
    calls.add('preview-recording $studioId $musicId');
    return previewUrl;
  }

  @override
  Future<void> close(String studioId) async => calls.add('close $studioId');
}

class FakeKaraokeMusicRepository extends FakeMusicRepository {
  final loaded = <String>[];
  Future<KaraokeSong> Function(String id) onSong = (id) async => song(id);

  @override
  Future<KaraokeSong> karaokeSong(String id) {
    loaded.add(id);
    return onSong(id);
  }
}

KaraokeSong song(String id, {List<LyricLine>? lyrics}) => KaraokeSong(
  id: id,
  title: 'Song $id',
  artist: 'Artist',
  trackUrl: 'https://cdn.test/$id.mp3',
  durationSeconds: 200,
  lyrics: lyrics ?? const [LyricLine(time: 0, text: 'la'), LyricLine(time: 10, text: 'la la')],
);

const karaokeMe = AppUser(id: 'me', email: 'me@x.y', username: 'mina', name: 'Mina');

/// Everything the karaoke screen talks to, faked: the room's socket, the
/// backing track and preview players, the microphone, uploads, and the REST
/// calls. [overrides] puts them in a provider scope.
class KaraokeFakes {
  KaraokeFakes({this.takeBytes = 5000}) {
    // The server accepts a chunk unless a test says otherwise.
    socket.ackReplies['audio_chunk'] = (_) => <String, Object?>{};
  }

  /// How big the microphone's file is. Under 2048 counts as silence.
  final int takeBytes;
  final socket = FakeRoomSocket(connected: true);
  final backing = FakeAudioEngine();
  final preview = FakeAudioEngine();
  final recorder = FakeVoiceRecorder();
  final uploads = FakeFileUploadRepository();
  final studio = FakeKaraokeStudioRepository();
  final music = FakeKaraokeMusicRepository();

  List<Override> get overrides => [
    ensureRoomSocketProvider.overrideWithValue(() async => socket),
    backingEngineProvider.overrideWithValue(backing),
    previewEngineProvider.overrideWithValue(preview),
    audioEngineProvider.overrideWithValue(FakeAudioEngine()),
    playerSessionStoreProvider.overrideWithValue(InMemoryPlayerSessionStore()),
    likedSongsStoreProvider.overrideWithValue(InMemoryLikedSongsStore()),
    voiceRecorderFactoryProvider.overrideWithValue(() => recorder),
    fileUploadRepositoryProvider.overrideWithValue(uploads),
    studioRepositoryProvider.overrideWithValue(studio),
    musicRepositoryProvider.overrideWithValue(music),
    lyricsAlignerProvider.overrideWithValue(NoTimingsAligner()),
    takeFileSizeProvider.overrideWithValue((_) async => takeBytes),
    currentUserProvider.overrideWithValue(karaokeMe),
  ];
}
