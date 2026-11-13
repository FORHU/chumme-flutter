import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';

final pushApiProvider = Provider<PushApi>((ref) => PushApi(ref.watch(dioProvider)));

/// This device's push token on the server (chumme-api `device.route.ts`).
class PushApi {
  PushApi(this._dio);

  final Dio _dio;

  /// `POST /api/v1/devices/push-token`. Safe to repeat: the server keys rows
  /// on the token, so it moves to whoever signed in last.
  Future<void> register({
    required String token,
    required String platform,
    String? appVersion,
  }) async {
    await guardApi(
      () => _dio.post<Object?>(
        '/api/v1/devices/push-token',
        data: {'token': token, 'platform': platform, 'appVersion': ?appVersion},
      ),
    );
  }

  /// `DELETE /api/v1/devices/push-token`. Needs the session, so call it
  /// before signing out clears the tokens.
  Future<void> unregister(String token) async {
    await guardApi(
      () => _dio.delete<Object?>('/api/v1/devices/push-token', data: {'token': token}),
    );
  }
}
