import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/json.dart';

final syntheticVoiceRepositoryProvider = Provider(
  (ref) => SyntheticVoiceRepository(ref.watch(dioProvider)),
);

class SyntheticVoice {
  const SyntheticVoice({
    required this.name,
    required this.languages,
    required this.gender,
    this.displayName,
  });

  factory SyntheticVoice.fromJson(Json json) => SyntheticVoice(
    name: json['name'] as String,
    languages: (json['languageCodes'] as List).cast<String>(),
    gender: json['ssmlGender'] as String? ?? '',
    displayName: json['displayName'] as String?,
  );

  final String name;
  final List<String> languages;
  final String gender;
  final String? displayName;

  String label(String language) => displayName?.isNotEmpty == true
      ? displayName!
      : name.replaceFirst('$language-', '').replaceAll('-', ' ');
}

class GeneratedVoiceComment {
  const GeneratedVoiceComment({
    required this.fileId,
    required this.audioUrl,
    required this.duration,
    required this.waveform,
  });

  factory GeneratedVoiceComment.fromJson(Json json) => GeneratedVoiceComment(
    fileId: json['fileId'] as String,
    audioUrl: json['audioUrl'] as String,
    duration: (json['duration'] as num).toDouble(),
    waveform: (json['waveform'] as List).cast<num>().map((value) => value.toDouble()).toList(),
  );

  final String fileId;
  final String audioUrl;
  final double duration;
  final List<double> waveform;
}

class SyntheticVoiceRepository {
  SyntheticVoiceRepository(this._dio);
  final Dio _dio;

  Future<List<SyntheticVoice>> voices() async {
    final response = await guardApi(() => _dio.get<Object?>('/api/v1/synthetic-voice/voices'));
    final body = unwrapObject(response.data);
    return unwrapList(body['voices']).map(SyntheticVoice.fromJson).toList();
  }

  Future<GeneratedVoiceComment> generate({
    required String text,
    required String voiceName,
    required String languageCode,
    String? ambienceFileId,
    double ambienceLevel = 0.15,
  }) async {
    final response = await guardApi(
      () => _dio.post<Object?>(
        '/api/v1/synthetic-voice/generate',
        data: {
          'text': text,
          'voiceName': voiceName,
          'languageCode': languageCode,
          'ambienceFileId': ?ambienceFileId,
          if (ambienceFileId != null) 'ambienceLevel': ambienceLevel,
        },
        options: Options(receiveTimeout: const Duration(seconds: 120)),
      ),
    );
    return GeneratedVoiceComment.fromJson(unwrapObject(response.data));
  }
}
