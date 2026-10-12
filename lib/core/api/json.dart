/// Helpers for chumme-api response bodies, which arrive both bare and wrapped
/// in `{ data: ... }` depending on the endpoint.
library;

typedef Json = Map<String, dynamic>;

/// `{ data: X }` → X, otherwise the body itself.
Object? unwrapData(Object? body) {
  if (body is Map && body.containsKey('data')) return body['data'];
  return body;
}

/// Unwraps and casts to a JSON object, or throws [FormatException].
Json unwrapObject(Object? body) {
  final value = unwrapData(body);
  if (value is Map<String, dynamic>) return value;
  throw FormatException('Expected a JSON object, got ${value.runtimeType}');
}

/// List endpoints answer either `{ data: T[] }` or a bare `T[]`; anything else
/// is treated as empty (same as RN `listFrom`).
List<Json> unwrapList(Object? body) {
  final value = unwrapData(body);
  if (value is List) return value.whereType<Json>().toList();
  return const [];
}

/// Some endpoints return an error envelope with a 2xx status. Returns its
/// message if [body] is one, otherwise null (RN `assertNotErrorEnvelope`).
String? errorEnvelopeMessage(Object? body) {
  if (body is! Map) return null;
  final status = body['statusCode'];
  final isError =
      body['error'] != null || (status is num && status >= 400) || body['success'] == false;
  if (!isError) return null;
  final raw = body['message'];
  final message = raw is List ? (raw.isEmpty ? null : raw.first) : raw;
  return message is String && message.isNotEmpty ? message : 'Request failed';
}
