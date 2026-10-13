import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/api/json.dart';

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(dioProvider)),
);

/// Signup, email verification and password reset. Login, Google SSO, logout and
/// `/users/me` live in `core/auth/auth_api.dart`, because the session needs them.
///
/// Every call throws [ApiException] on failure with a readable message, so a
/// screen never advances on a code that was never sent. Port of the matching
/// functions in RN `services/api/auth.service.ts`.
class AuthRepository {
  AuthRepository(this._dio);

  final Dio _dio;

  /// `POST /api/v1/auth/register`. Doesn't sign in: the account must verify
  /// its email first. A duplicate username or email comes back as an error.
  Future<void> register({
    required String name,
    required String username,
    required String email,
    required String password,
  }) => _post('/api/v1/auth/register', {
    'name': name,
    'username': username,
    'email': email,
    'password': password,
  }, fallback: 'Registration failed. Please try again.');

  /// `POST /api/v1/auth/verify-email` with the emailed 6-digit code.
  Future<void> verifyEmail(String email, String otpCode) => _post('/api/v1/auth/verify-email', {
    'email': email,
    'otpCode': otpCode,
  }, fallback: 'Verification failed');

  /// `POST /api/v1/auth/verify-otp`: checks a password-reset code.
  Future<void> verifyOtp(String email, String otpCode) => _post('/api/v1/auth/verify-otp', {
    'email': email,
    'otpCode': otpCode,
  }, fallback: 'Invalid code');

  /// `POST /api/v1/auth/resend-verification-otp`. Returns the server's
  /// message, which says "already verified" when there's nothing to send.
  Future<String> resendVerificationOtp(String email) async {
    final body = await _post('/api/v1/auth/resend-verification-otp', {
      'email': email,
    }, fallback: 'Failed to send verification code');
    return _message(body);
  }

  /// `POST /api/v1/auth/forgot-password`: emails a reset code.
  Future<void> forgotPassword(String email) => _post('/api/v1/auth/forgot-password', {
    'email': email,
  }, fallback: 'Failed to send reset code');

  /// `POST /api/v1/auth/reset-password` with the code from [verifyOtp].
  Future<void> resetPassword(String email, String otpCode, String newPassword) => _post(
    '/api/v1/auth/reset-password',
    {'email': email, 'otpCode': otpCode, 'newPassword': newPassword},
    fallback: 'Failed to reset password',
  );

  Future<Object?> _post(String path, Object? data, {required String fallback}) async {
    final Response<Object?> res;
    try {
      res = await _dio.post<Object?>(path, data: data);
    } on DioException catch (e) {
      final error = ApiException.fromDio(e);
      // No server message: use the screen's wording, and RN's for a conflict.
      if (ApiException.serverMessage(e.response?.data) == null && !error.isNetwork) {
        throw ApiException(
          message: error.statusCode == 409 ? 'That username or email is already taken' : fallback,
          kind: error.kind,
          statusCode: error.statusCode,
          data: error.data,
          url: error.url,
        );
      }
      throw error;
    }
    // Some endpoints answer an error envelope with a 2xx status.
    final envelopeError = errorEnvelopeMessage(res.data);
    if (envelopeError != null) {
      throw ApiException(
        message: envelopeError == 'Request failed' ? fallback : envelopeError,
        kind: ApiErrorKind.server,
        statusCode: res.statusCode,
        data: res.data,
      );
    }
    return res.data;
  }

  static String _message(Object? body) {
    final inner = unwrapData(body);
    for (final level in [inner, body]) {
      if (level is Map && level['message'] is String) return level['message'] as String;
    }
    return '';
  }
}
