import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/env.dart';
import '../auth/auth_session.dart';
import '../logging/logger.dart';
import '../storage/token_storage.dart';
import 'api_exception.dart';

/// The shared Dio instance. Feature repositories take this and never build
/// their own, so every request gets the auth header and 401 handling.
final dioProvider = Provider<Dio>((ref) {
  final dio = Dio(
    BaseOptions(
      baseUrl: Env.apiBaseUrl,
      headers: {'Content-Type': 'application/json'},
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 30),
      sendTimeout: const Duration(seconds: 30),
    ),
  );
  dio.interceptors.add(
    AuthInterceptor(
      dio: dio,
      storage: ref.read(tokenStorageProvider),
      // Read lazily: the session provider itself depends on Dio.
      onForceLogout: () => ref.read(authSessionProvider.notifier).onForcedLogout(),
    ),
  );
  return dio;
});

/// Turns every [DioException] into an [ApiException]. Wrap repository calls:
///
/// ```dart
/// final res = await guardApi(() => dio.get('/api/v1/users/me'));
/// ```
Future<Response<T>> guardApi<T>(Future<Response<T>> Function() call) async {
  try {
    return await call();
  } on DioException catch (e) {
    if (e.error is ApiException) throw e.error! as ApiException;
    throw ApiException.fromDio(e);
  }
}

/// Attaches the bearer token and handles 401s, mirroring the interceptors in
/// RN `api/client.ts`:
///
/// - Never refreshes for `/auth/` endpoints (a 401 there means wrong
///   credentials, not an expired session).
/// - Refreshes once per request via `POST /api/v1/auth/refresh-token`, then
///   retries it with the new token.
/// - If refresh fails, clears the session and calls [onForceLogout].
///
/// It is a queued interceptor, so when several requests 401 together only the
/// first refreshes; the rest see the token changed and just retry.
class AuthInterceptor extends QueuedInterceptor {
  AuthInterceptor({required this.dio, required this.storage, required this.onForceLogout});

  final Dio dio;
  final TokenStorage storage;
  final void Function() onForceLogout;

  /// Interceptor-free client for the refresh call and the retry. Retrying
  /// through [dio] would deadlock: a second 401 queues behind the onError
  /// that is still waiting for it.
  late final Dio _plain = Dio(
    BaseOptions(
      baseUrl: dio.options.baseUrl,
      connectTimeout: dio.options.connectTimeout,
      receiveTimeout: dio.options.receiveTimeout,
    ),
  );

  static const _retriedKey = '_retried';

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    final token = await storage.readAccessToken();
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final request = err.requestOptions;
    final isAuthEndpoint = request.path.contains('/auth/');
    final alreadyRetried = request.extra[_retriedKey] == true;

    if (err.response?.statusCode != 401 || isAuthEndpoint || alreadyRetried) {
      return handler.next(err);
    }

    // Another request already refreshed while this one waited in the queue.
    final current = await storage.readAccessToken();
    final sentWith = request.headers['Authorization'];
    if (current != null && sentWith != 'Bearer $current') {
      return _retry(request, current, handler, err);
    }

    final fresh = await _refresh();
    if (fresh != null) return _retry(request, fresh, handler, err);

    Log.warn('[api] Token refresh failed. Forcing logout.');
    await storage.clear();
    onForceLogout();
    handler.next(err);
  }

  /// Returns the new access token, or null if the session can't be renewed.
  Future<String?> _refresh() async {
    final refreshToken = await storage.readRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) return null;
    try {
      final res = await _plain.post<Map<String, dynamic>>(
        '/api/v1/auth/refresh-token',
        data: {'refreshToken': refreshToken},
      );
      final body = res.data;
      final data = body?['data'] is Map ? body!['data'] as Map : body;
      final access = data?['accessToken'];
      if (access is! String || access.isEmpty) return null;
      await storage.writeAccessToken(access);
      // RN only stores the access token; keep a rotated refresh token if the API sends one.
      final rotated = data?['refreshToken'];
      if (rotated is String && rotated.isNotEmpty) await storage.writeRefreshToken(rotated);
      return access;
    } on DioException catch (e) {
      Log.warn('[api] Token refresh error: ${e.response?.statusCode ?? e.type}');
      return null;
    }
  }

  Future<void> _retry(
    RequestOptions request,
    String token,
    ErrorInterceptorHandler handler,
    DioException original,
  ) async {
    request.headers['Authorization'] = 'Bearer $token';
    request.extra[_retriedKey] = true;
    try {
      handler.resolve(await _plain.fetch<dynamic>(request));
    } on DioException catch (e) {
      handler.next(e);
    } catch (_) {
      handler.next(original);
    }
  }
}
