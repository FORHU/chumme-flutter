import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import 'moderation_models.dart';

final moderationRepositoryProvider = Provider(
  (ref) => ModerationRepository(ref.watch(dioProvider)),
);

/// Report and block. RN `services/api/moderation.service.ts`.
///
/// Block and unblock are idempotent on the server, so retrying after a
/// timeout is safe. Reporting the same target again while the first report is
/// open returns that report instead of filing another.
class ModerationRepository {
  ModerationRepository(this._dio);

  final Dio _dio;

  /// `POST /api/v1/reports`.
  Future<void> submitReport({
    required ReportTargetType targetType,
    required String targetId,
    required ReportReason reason,
    String? details,
  }) async {
    final trimmed = details?.trim();
    await guardApi(
      () => _dio.post<Object?>(
        '/api/v1/reports',
        data: {
          'targetType': targetType.name,
          'targetId': targetId,
          'reason': reason.wire,
          if (trimmed != null && trimmed.isNotEmpty) 'details': trimmed,
        },
      ),
    );
  }

  /// `POST /api/v1/users/:id/block`.
  Future<void> block(String userId) async {
    await guardApi(() => _dio.post<Object?>('/api/v1/users/$userId/block'));
  }

  /// `DELETE /api/v1/users/:id/block`.
  Future<void> unblock(String userId) async {
    await guardApi(() => _dio.delete<Object?>('/api/v1/users/$userId/block'));
  }

  /// `GET /api/v1/users/me/blocks`, most recent first as the API sends it.
  Future<List<BlockedUser>> blockedUsers() async {
    final res = await guardApi(() => _dio.get<Object?>('/api/v1/users/me/blocks'));
    return unwrapList(res.data).map(BlockedUser.fromJson).toList();
  }
}
