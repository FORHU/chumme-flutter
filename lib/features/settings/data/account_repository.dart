import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/api/avatar_url.dart' show coverPhotoField;
import '../../../core/api/json.dart';
import '../../../core/storage/token_storage.dart';

final accountRepositoryProvider = Provider(
  (ref) => AccountRepository(ref.watch(dioProvider), ref.watch(tokenStorageProvider)),
);

/// Changing your own login details, and deleting the account. RN
/// `auth.service.ts` (change-password / change-email) and `user.service.ts`.
///
/// Password and email changes are two calls each: the first stages the change
/// and emails a code, the second redeems it. Nothing changes until the code
/// comes back. A 401 from the password calls means the current password is
/// wrong, not an expired session: the interceptor never refreshes or signs out
/// for `/auth/` URLs.
class AccountRepository {
  AccountRepository(this._dio, this._tokens);

  final Dio _dio;
  final TokenStorage _tokens;

  /// Checks [currentPassword] and emails a code. Returns where it was sent.
  Future<String?> requestPasswordChange(String currentPassword) async {
    final body = await _post(
      '/api/v1/auth/change-password/request',
      {'currentPassword': currentPassword},
      fallback: 'Failed to start password change',
      unauthorized: 'Your current password is incorrect',
    );
    return _field(body, 'email');
  }

  /// Sets [newPassword]. Other devices are signed out; this one sends its
  /// refresh token so the server spares it.
  Future<void> confirmPasswordChange({
    required String currentPassword,
    required String otpCode,
    required String newPassword,
  }) async {
    final refreshToken = await _tokens.readRefreshToken();
    await _post(
      '/api/v1/auth/change-password/confirm',
      {
        'currentPassword': currentPassword,
        'otpCode': otpCode,
        'newPassword': newPassword,
        'refreshToken': ?refreshToken,
      },
      fallback: 'Failed to change password',
      unauthorized: 'Your current password is incorrect',
    );
  }

  /// Emails a code to [email], the new address. The account keeps its current
  /// address until [confirmEmailChange]. Returns the pending address.
  Future<String?> requestEmailChange(String email) async {
    final body = await _post('/api/v1/auth/change-email/request', {
      'email': email,
    }, fallback: 'Failed to start email change');
    return _field(body, 'pendingEmail');
  }

  /// Returns the confirmed address.
  Future<String?> confirmEmailChange(String otpCode) async {
    final body = await _post('/api/v1/auth/change-email/confirm', {
      'otpCode': otpCode,
    }, fallback: 'Failed to confirm email change');
    return _field(body, 'email');
  }

  /// Best effort: the staged change expires on its own in five minutes.
  Future<void> cancelEmailChange() async {
    try {
      await _dio.post<Object?>('/api/v1/auth/change-email/cancel');
    } on DioException {
      // Nothing to recover.
    }
  }

  /// `PATCH /api/v1/users/me`.
  Future<void> updateUsername(String username) =>
      _patchMe({'username': username}, fallback: 'Could not update your username');

  /// `PATCH /api/v1/users/me` with only the fields given. [avatarFileId] is
  /// the id of an uploaded file: the API holds `avatar` as a file relation and
  /// rejects a URL with `"avatar" must be a valid GUID`.
  Future<void> updateProfile({String? name, String? username, String? avatarFileId}) => _patchMe({
    'name': ?name,
    'username': ?username,
    'avatar': ?avatarFileId,
  }, fallback: 'Failed to update profile');

  /// Sent on its own, so a server that refuses the field can't take a name
  /// or photo change down with it. Unused while `coverSavesToServer` is off.
  /// See [coverPhotoField].
  Future<void> updateCoverPhoto(String fileId) =>
      _patchMe({coverPhotoField: fileId}, fallback: 'Failed to update cover photo');

  Future<void> _patchMe(Json fields, {required String fallback}) async {
    final res = await guardApi(() => _dio.patch<Object?>('/api/v1/users/me', data: fields));
    _throwIfEnvelope(res, fallback);
  }

  /// `DELETE /api/v1/users/me`.
  Future<void> deleteAccount() async {
    await guardApi(() => _dio.delete<Object?>('/api/v1/users/me'));
  }

  Future<Object?> _post(
    String path,
    Object? data, {
    required String fallback,
    String? unauthorized,
  }) async {
    final Response<Object?> res;
    try {
      res = await _dio.post<Object?>(path, data: data);
    } on DioException catch (e) {
      final error = ApiException.fromDio(e);
      final status = error.statusCode;
      final serverSaid = ApiException.serverMessage(e.response?.data);
      if (unauthorized != null && (status == 401 || status == 403)) {
        throw _with(error, serverSaid ?? unauthorized);
      }
      if (serverSaid == null && !error.isNetwork) throw _with(error, fallback);
      throw error;
    }
    _throwIfEnvelope(res, fallback);
    return res.data;
  }

  static void _throwIfEnvelope(Response<Object?> res, String fallback) {
    // Some endpoints answer an error envelope with a 2xx status.
    final message = errorEnvelopeMessage(res.data);
    if (message == null) return;
    throw ApiException(
      message: message == 'Request failed' ? fallback : message,
      kind: ApiErrorKind.server,
      statusCode: res.statusCode,
      data: res.data,
    );
  }

  static ApiException _with(ApiException e, String message) => ApiException(
    message: message,
    kind: e.kind,
    statusCode: e.statusCode,
    data: e.data,
    url: e.url,
  );

  /// `{ data: { [key]: '...' } }` → the string, if any.
  static String? _field(Object? body, String key) {
    final data = unwrapData(body);
    final value = data is Map ? data[key] : null;
    return value is String && value.isNotEmpty ? value : null;
  }
}
