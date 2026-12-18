import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// One canned answer: status, JSON body, and where a redirect landed.
typedef FakeReply = ({int status, Object? body, String? redirectTo});

FakeReply reply(Object? body, {int status = 200, String? redirectTo}) =>
    (status: status, body: body, redirectTo: redirectTo);

/// A body sent as is, not as JSON: a web page, say.
class RawBody {
  const RawBody(this.text, {this.contentType = 'text/html; charset=utf-8'});

  final String text;
  final String contentType;
}

/// A web page answering with [html].
FakeReply webPage(String html, {int status = 200, String? redirectTo}) =>
    reply(RawBody(html), status: status, redirectTo: redirectTo);

/// Dio adapter that answers from [routes] keyed `'METHOD host/path'` (or just
/// `'METHOD /path'` for relative requests) and records every request. An
/// unknown route fails like a dropped connection.
class FakeHttp implements HttpClientAdapter {
  FakeHttp(this.routes);

  final Map<String, FakeReply> routes;
  final requests = <RequestOptions>[];

  /// A Dio on this adapter, statuses not thrown (repositories that use
  /// `guardApi` still turn 4xx into ApiException themselves).
  Dio dio({bool throwOnStatus = false}) => Dio(
    BaseOptions(baseUrl: 'https://api.test', validateStatus: throwOnStatus ? null : (_) => true),
  )..httpClientAdapter = this;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final uri = options.uri;
    final route =
        routes['${options.method} ${uri.host}${uri.path}'] ??
        routes['${options.method} ${uri.path}'];
    if (route == null) throw DioException.connectionError(requestOptions: options, reason: 'off');
    final raw = route.body;
    final body = ResponseBody.fromString(
      raw is RawBody ? raw.text : (raw == null ? '' : jsonEncode(raw)),
      route.status,
      headers: {
        Headers.contentTypeHeader: [raw is RawBody ? raw.contentType : Headers.jsonContentType],
      },
    );
    if (route.redirectTo != null) {
      body.redirects = [RedirectRecord(301, 'GET', Uri.parse(route.redirectTo!))];
    }
    return body;
  }

  @override
  void close({bool force = false}) {}
}
