import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'storage_keys.dart';

final tokenStorageProvider = Provider<TokenStorage>((ref) => TokenStorage());

/// Session tokens and the cached user, kept in the platform keystore.
///
/// The RN app keeps these in AsyncStorage (plain text); Flutter uses secure
/// storage from day one. The access token is also cached in memory so the
/// request interceptor doesn't read the keystore on every call (RN does the
/// same with `_cachedAccessToken`).
class TokenStorage {
  TokenStorage([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  String? _cachedAccessToken;
  bool _cacheLoaded = false;

  Future<String?> readAccessToken() async {
    if (!_cacheLoaded) {
      _cachedAccessToken = await _storage.read(key: StorageKeys.accessToken);
      _cacheLoaded = true;
    }
    return _cachedAccessToken;
  }

  Future<String?> readRefreshToken() => _storage.read(key: StorageKeys.refreshToken);

  Future<void> writeAccessToken(String token) async {
    _cachedAccessToken = token;
    _cacheLoaded = true;
    await _storage.write(key: StorageKeys.accessToken, value: token);
  }

  Future<void> writeRefreshToken(String token) =>
      _storage.write(key: StorageKeys.refreshToken, value: token);

  Future<Map<String, dynamic>?> readUser() async {
    final raw = await _storage.read(key: StorageKeys.user);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  Future<void> writeUser(Map<String, dynamic> user) =>
      _storage.write(key: StorageKeys.user, value: jsonEncode(user));

  /// Clears tokens and user. Called on logout and on force-logout.
  Future<void> clear() async {
    _cachedAccessToken = null;
    _cacheLoaded = true;
    await Future.wait([
      _storage.delete(key: StorageKeys.accessToken),
      _storage.delete(key: StorageKeys.refreshToken),
      _storage.delete(key: StorageKeys.user),
    ]);
  }
}
