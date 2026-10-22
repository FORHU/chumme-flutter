import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// HTTP client for third-party hosts (oEmbed endpoints, share-link
/// redirects). Unlike `dioProvider` it carries no auth header, base URL or
/// refresh logic, which must never reach another host.
///
/// Statuses aren't thrown: for these endpoints a 404 or 429 is an answer the
/// caller branches on, not a failure.
final externalDioProvider = Provider<Dio>(
  (ref) => Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 6),
      validateStatus: (_) => true,
    ),
  ),
);
