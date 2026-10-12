import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';

final sseClientProvider = Provider<SseClient>((ref) => SseClient(ref.watch(dioProvider)));

/// One Server-Sent Event.
class SseEvent {
  const SseEvent({required this.data, this.event, this.id});

  final String? event;
  final String data;
  final String? id;

  /// Decodes [data] as JSON; null if it isn't JSON.
  Object? get json {
    try {
      return jsonDecode(data);
    } on FormatException {
      return null;
    }
  }
}

/// Streams SSE over the shared [Dio] (so it gets the auth header), replacing
/// `react-native-sse` in the RN app. The AI chat stream is a POST with a JSON
/// body whose events carry `{ type: 'chunk' | 'complete' | 'error', ... }`.
///
/// ```dart
/// final cancel = CancelToken();
/// await for (final e in sse.post('/api/v1/chat/stream', body: {...}, cancelToken: cancel)) {
///   final msg = e.json as Map?;
///   if (msg?['type'] == 'chunk') ...
/// }
/// // cancel.cancel() to stop early (ends the stream cleanly).
/// ```
class SseClient {
  SseClient(this._dio);

  final Dio _dio;

  Stream<SseEvent> post(String path, {Object? body, CancelToken? cancelToken}) =>
      _stream('POST', path, body: body, cancelToken: cancelToken);

  Stream<SseEvent> get(String path, {CancelToken? cancelToken}) =>
      _stream('GET', path, cancelToken: cancelToken);

  Stream<SseEvent> _stream(
    String method,
    String path, {
    Object? body,
    CancelToken? cancelToken,
  }) async* {
    final Response<ResponseBody> res;
    try {
      res = await _dio.request<ResponseBody>(
        path,
        data: body,
        cancelToken: cancelToken,
        options: Options(
          method: method,
          responseType: ResponseType.stream,
          headers: {'Accept': 'text/event-stream', 'Cache-Control': 'no-cache'},
          // Replies can stream for a long time; don't cut them off at 30s.
          receiveTimeout: const Duration(minutes: 5),
        ),
      );
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) return;
      throw ApiException.fromDio(e);
    }

    final lines = res.data!.stream
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter());

    String? event;
    String? id;
    final data = StringBuffer();
    var hasData = false;

    try {
      await for (final line in lines) {
        if (line.isEmpty) {
          // Blank line = end of one event.
          if (hasData) yield SseEvent(event: event, data: data.toString(), id: id);
          event = null;
          id = null;
          data.clear();
          hasData = false;
          continue;
        }
        if (line.startsWith(':')) continue; // comment / keep-alive
        final colon = line.indexOf(':');
        final field = colon == -1 ? line : line.substring(0, colon);
        var value = colon == -1 ? '' : line.substring(colon + 1);
        if (value.startsWith(' ')) value = value.substring(1);
        switch (field) {
          case 'event':
            event = value;
          case 'id':
            id = value;
          case 'data':
            if (hasData) data.write('\n');
            data.write(value);
            hasData = true;
        }
      }
      if (hasData) yield SseEvent(event: event, data: data.toString(), id: id);
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) return;
      throw ApiException.fromDio(e);
    }
  }
}
