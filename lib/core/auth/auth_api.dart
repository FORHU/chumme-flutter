import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../api/json.dart';
import 'app_user.dart';

final authApiProvider = Provider<AuthApi>((ref) => AuthApi(ref.watch(dioProvider)));

/// Tokens + user returned by login, Google SSO and signup.
class AuthTokens {
  const AuthTokens({required this.accessToken, this.refreshToken, this.user});

  final String accessToken;
  // Both seen missing on SSO responses.
  final String? refreshToken;
  final AppUser? user;
}

/// What a login attempt resolved to (RN `LoginResult`).
sealed class LoginResult {
  const LoginResult();
}

class LoginSuccess extends LoginResult {
  const LoginSuccess(this.tokens);
  final AuthTokens tokens;
}

class LoginNeedsVerification extends LoginResult {
  const LoginNeedsVerification(this.email);
  final String? email;
}

class LoginRejected extends LoginResult {
  const LoginRejected(this.message);
  final String? message;
}

/// The session-level auth calls the core needs: login, logout, current user.
/// Signup / verify / forgot-password live in `features/auth/data/`.
class AuthApi {
  AuthApi(this._dio);

  final Dio _dio;

  /// `POST /api/v1/auth/login`. Throws [ApiException] only when the server
  /// can't be reached; a credential rejection comes back as [LoginRejected] so
  /// the screen can show the server's message.
  Future<LoginResult> login(String email, String password) async {
    try {
      final res = await _dio.post<Object?>(
        '/api/v1/auth/login',
        data: {'email': email, 'password': password},
      );
      return parseLoginBody(res.data);
    } on DioException catch (e) {
      final error = ApiException.fromDio(e);
      if (error.isNetwork) throw error;
      return parseLoginBody(e.response?.data);
    }
  }

  /// `POST /api/v1/auth/google-sso`. The SSO body is classified like login.
  Future<LoginResult> loginWithGoogle(String idToken) async {
    final res = await guardApi(
      () => _dio.post<Object?>('/api/v1/auth/google-sso', data: {'idToken': idToken}),
    );
    return parseLoginBody(res.data);
  }

  /// `GET /api/v1/users/me`
  Future<AppUser> me() async {
    final res = await guardApi(() => _dio.get<Object?>('/api/v1/users/me'));
    return AppUser.fromJson(unwrapObject(res.data));
  }

  /// `POST /api/v1/onboarding/complete`, after the mic-permission step.
  Future<void> completeOnboarding() async {
    await guardApi(() => _dio.post<Object?>('/api/v1/onboarding/complete'));
  }

  /// `POST /api/v1/auth/logout`, revokes the refresh token server-side.
  Future<void> logout(String refreshToken) async {
    await guardApi(
      () => _dio.post<Object?>('/api/v1/auth/logout', data: {'refreshToken': refreshToken}),
    );
  }

  /// Classifies a login body by what it contains, not by which error fields it
  /// lacks, so a tokenless 2xx body never counts as a session. Bodies come
  /// both bare and wrapped in `{ data }`; both levels are checked.
  /// Port of RN `parseLoginBody` in `services/api/auth.service.ts`.
  static LoginResult parseLoginBody(Object? body) {
    final inner = body is Map<String, dynamic> && body['data'] is Map<String, dynamic>
        ? body['data'] as Map<String, dynamic>
        : null;
    final payload = inner ?? body;

    final tokens = _asTokens(payload);
    if (tokens != null) return LoginSuccess(tokens);

    final levels = [inner, body].whereType<Map<String, dynamic>>();
    if (levels.any((level) => level['requiresVerification'] == true)) {
      final user = levels
          .map((level) => level['user'])
          .whereType<Map<String, dynamic>>()
          .firstOrNull;
      final email = user?['email'];
      return LoginNeedsVerification(email is String ? email : null);
    }
    return LoginRejected(ApiException.serverMessage(inner) ?? ApiException.serverMessage(body));
  }

  static AuthTokens? _asTokens(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final access = value['accessToken'];
    final refresh = value['refreshToken'];
    final user = value['user'];
    if (access is! String || access.isEmpty) return null;
    if (refresh != null && refresh is! String) return null;
    if (user != null && (user is! Map<String, dynamic> || user['id'] is! String)) return null;
    return AuthTokens(
      accessToken: access,
      refreshToken: refresh as String?,
      user: user == null ? null : AppUser.fromJson(user as Map<String, dynamic>),
    );
  }
}
