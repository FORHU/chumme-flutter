import 'package:dio/dio.dart';

enum ApiErrorKind { network, timeout, cancelled, server, unknown }

/// Thrown for every failed request. Always carries a readable [message], so a
/// dead connection never surfaces as an empty error — same contract as RN
/// `ApiError` in `api/errors.ts`.
class ApiException implements Exception {
  ApiException({required this.message, required this.kind, this.statusCode, this.data, this.url});

  factory ApiException.fromDio(DioException e) {
    final status = e.response?.statusCode;
    final data = e.response?.data;
    final kind = switch (e.type) {
      DioExceptionType.connectionError => ApiErrorKind.network,
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout => ApiErrorKind.timeout,
      DioExceptionType.cancel => ApiErrorKind.cancelled,
      DioExceptionType.badResponse => ApiErrorKind.server,
      _ => e.error is Exception && e.response == null ? ApiErrorKind.network : ApiErrorKind.unknown,
    };
    return ApiException(
      message: serverMessage(data) ?? _fallbackMessage(kind, status),
      kind: kind,
      statusCode: status,
      data: data,
      url: e.requestOptions.uri.toString(),
    );
  }

  final String message;
  final ApiErrorKind kind;
  final int? statusCode;
  final Object? data;
  final String? url;

  bool get isNetwork => kind == ApiErrorKind.network || kind == ApiErrorKind.timeout;

  /// Pulls the message out of a Nest error body. Validation errors arrive as
  /// `message: string[]`, plain errors as `message: string`; some bodies only
  /// have `error`.
  static String? serverMessage(Object? body) {
    if (body is! Map) return null;
    final raw = body['message'];
    final message = raw is List ? (raw.isEmpty ? null : raw.first) : raw;
    if (message is String && message.isNotEmpty) return message;
    final error = body['error'];
    return error is String && error.isNotEmpty ? error : null;
  }

  static String _fallbackMessage(ApiErrorKind kind, int? status) => switch (kind) {
    ApiErrorKind.network => 'Could not reach the server — check your connection',
    ApiErrorKind.timeout => 'The server took too long to respond',
    ApiErrorKind.cancelled => 'Request was cancelled',
    _ => status != null ? 'Request failed with status $status' : 'Request failed',
  };

  @override
  String toString() => 'ApiException($statusCode, $kind): $message';
}
