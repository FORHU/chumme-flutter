import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import 'profile_models.dart';

final profileRepositoryProvider = Provider((ref) => ProfileRepository(ref.watch(dioProvider)));

/// Profile REST calls. RN `services/api/user.service.ts` and `getPosts` in
/// `post.service.ts`.
class ProfileRepository {
  ProfileRepository(this._dio);

  final Dio _dio;

  /// `GET /api/v1/users/:id`.
  Future<PublicProfile> user(String userId) async {
    final res = await guardApi(() => _dio.get<Object?>('/api/v1/users/$userId'));
    return PublicProfile.fromJson(unwrapObject(res.data));
  }

  /// `GET /api/v1/posts?userId=&page=&limit=`, newest first. Pages start at 0.
  Future<PostPage> posts(String userId, {int page = 0, int limit = 20}) async {
    final res = await guardApi(
      () => _dio.get<Object?>(
        '/api/v1/posts',
        queryParameters: {'userId': userId, 'page': page, 'limit': limit},
      ),
    );
    return PostPage.fromJson(res.data, page: page);
  }
}
