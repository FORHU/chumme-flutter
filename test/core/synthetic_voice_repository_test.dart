import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/voice/synthetic_voice_repository.dart';
import 'package:chumme/features/community/data/room_message.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_http.dart';

void main() {
  test('reads the current Google voice catalog', () async {
    final http = FakeHttp({
      'GET /api/v1/synthetic-voice/voices': reply({
        'voices': [
          {
            'name': 'en-US-Neural2-A',
            'languageCodes': ['en-US'],
            'ssmlGender': 'MALE',
          },
        ],
      }),
    });
    final voices = await SyntheticVoiceRepository(http.dio()).voices();
    expect(voices.single.label('en-US'), 'Neural2 A');
    expect(voices.single.languages, ['en-US']);
  });

  test('generates a draft without publishing and sends the ambience settings', () async {
    final http = FakeHttp({
      'POST /api/v1/synthetic-voice/generate': reply({
        'fileId': 'draft',
        'audioUrl': 'https://cdn.test/draft.mp3',
        'duration': 2.5,
        'waveform': [0.1, 0.2],
        'isSynthetic': true,
      }, status: 201),
    });
    final draft = await SyntheticVoiceRepository(http.dio()).generate(
      text: 'Great goal!',
      voiceName: 'voice',
      languageCode: 'en-US',
      ambienceFileId: 'ambience',
      ambienceLevel: 0.1,
    );
    expect(draft.fileId, 'draft');
    expect(draft.duration, 2.5);
    expect(http.requests.single.data, {
      'text': 'Great goal!',
      'voiceName': 'voice',
      'languageCode': 'en-US',
      'ambienceFileId': 'ambience',
      'ambienceLevel': 0.1,
    });
  });

  test('reports a generation failure instead of returning a draft', () async {
    final http = FakeHttp({
      'POST /api/v1/synthetic-voice/generate': reply({'message': 'TTS unavailable'}, status: 503),
    });
    await expectLater(
      SyntheticVoiceRepository(http.dio(throwOnStatus: true))
          .generate(text: 'Hi', voiceName: 'voice', languageCode: 'en-US'),
      throwsA(isA<ApiException>()),
    );
  });

  test('AI disclosure survives both history and socket message shapes', () {
    final raw = {
      'fileUrl': 'https://cdn.test/ai.mp3',
      'metaData': {
        'duration': 2,
        'syntheticVoice': {'version': 1},
      },
    };
    expect(VoiceNote.fromMessageJson({'voiceMessage': raw})!.isSynthetic, isTrue);
    expect(
      VoiceNote.fromMessageJson({
        'voiceNote': {'duration': 2, 'isSynthetic': true},
      })!.isSynthetic,
      isTrue,
    );
    expect(
      VoiceNote.fromMessageJson({
        'voiceNote': {'duration': 2, 'isSynthetic': false},
        'voiceMessage': raw,
      })!.isSynthetic,
      isTrue,
    );
    expect(
      VoiceNote.fromMessageJson({
        'voiceMessage': {
          'fileUrl': 'human.mp3',
          'metaData': {'duration': 2},
        },
      })!.isSynthetic,
      isFalse,
    );
  });

  test('members have seven seconds and staff have thirty seconds', () {
    for (final role in ['USER', 'CREATOR', 'ADMIN', 'SUPER_ADMIN', 'DEVELOPER']) {
      final user = AppUser.fromJson({'id': 'user', 'role': role});
      expect(
        user.syntheticVoiceMaxSeconds,
        ['ADMIN', 'SUPER_ADMIN', 'DEVELOPER'].contains(role) ? 30 : 7,
      );
    }
  });
}
