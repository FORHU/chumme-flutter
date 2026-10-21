import 'dart:convert';
import 'dart:typed_data';

import 'package:chumme/features/community/data/link_preview_repository.dart';
import 'package:chumme/features/community/data/meta_embed.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers by host + path; a HEAD can report where its redirects landed.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.routes);

  final Map<String, ({int status, Object? body, String? redirectTo})> routes;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final route = routes['${options.method} ${options.uri.host}${options.uri.path}'];
    if (route == null) throw DioException.connectionError(requestOptions: options, reason: 'off');
    final body = ResponseBody.fromString(
      route.body == null ? '' : jsonEncode(route.body),
      route.status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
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

LinkPreviewRepository _repo(_FakeAdapter adapter) => LinkPreviewRepository(
  Dio(BaseOptions(validateStatus: (_) => true))..httpClientAdapter = adapter,
);

void main() {
  test('a tt.site share link expands to a photo post, never a playable id', () async {
    final adapter = _FakeAdapter({
      'HEAD www.tt.site/t/ZSgS1kEfR/': (
        status: 200,
        body: null,
        redirectTo: 'https://www.tiktok.com/@someone/photo/7695943040606670088?_r=1&_t=x',
      ),
      'GET www.tiktok.com/oembed': (
        status: 200,
        body: {
          'title': 'balita',
          'author_name': 'someone',
          'thumbnail_url': 'https://p16.tiktokcdn.com/x.jpg',
          'embed_product_id': '7695943040606670088',
        },
        redirectTo: null,
      ),
    });
    final preview = await _repo(adapter).tiktok('https://www.tt.site/t/ZSgS1kEfR/');
    expect(preview.isPhoto, isTrue);
    expect(preview.videoId, isNull);
    expect(preview.thumbnailUrl, isNotNull);
    expect(preview.resolved, isTrue);
    // Tracking from the redirect isn't passed on to oEmbed.
    expect(
      adapter.requests.last.queryParameters['url'],
      'https://www.tiktok.com/@someone/photo/7695943040606670088',
    );
  });

  test('a rate-limited TikTok lookup is not resolved, so it gets retried', () async {
    final adapter = _FakeAdapter({
      'GET www.tiktok.com/oembed': (status: 429, body: null, redirectTo: null),
    });
    final preview = await _repo(adapter)
        .tiktok('https://www.tiktok.com/@a/video/7234567890123456789');
    expect(preview.videoId, '7234567890123456789');
    expect(preview.resolved, isFalse);
  });

  test('YouTube: answers, permanent misses, and offline', () async {
    final ok = _FakeAdapter({
      'GET www.youtube.com/oembed': (
        status: 200,
        body: {'title': 'Song', 'author_name': 'Band'},
        redirectTo: null,
      ),
    });
    expect((await _repo(ok).youtube('dQw4w9WgXcQ'))?.title, 'Song');

    final gone = _FakeAdapter({
      'GET www.youtube.com/oembed': (status: 404, body: null, redirectTo: null),
    });
    final missing = await _repo(gone).youtube('dQw4w9WgXcQ');
    expect(missing, isNotNull); // an answer: kept, not retried
    expect(missing!.title, isNull);

    expect(await _repo(_FakeAdapter({})).youtube('dQw4w9WgXcQ'), isNull); // offline: retried
  });

  test('Instagram rate limits are told apart from unavailable posts', () async {
    final link = parseMetaLink('https://www.instagram.com/reel/DesNEknzy5h/')!;
    final limited = _FakeAdapter({
      'GET graph.facebook.com/v25.0/instagram_oembed': (
        status: 400,
        body: {
          'error': {'code': 4},
        },
        redirectTo: null,
      ),
    });
    expect((await _repo(limited).metaEmbed(link, 326)).failure, MetaEmbedFailure.rateLimited);

    final ok = _FakeAdapter({
      'GET graph.facebook.com/v25.0/instagram_oembed': (
        status: 200,
        body: {'html': '<blockquote class="instagram-media"></blockquote>'},
        redirectTo: null,
      ),
    });
    expect((await _repo(ok).metaEmbed(link, 326)).html, contains('instagram-media'));
  });

  test('a Facebook share link is resolved before building the plugin', () async {
    final link = parseMetaLink('https://www.facebook.com/share/r/AbCdE12345/')!;
    final adapter = _FakeAdapter({
      'HEAD www.facebook.com/share/r/AbCdE12345/': (
        status: 200,
        body: null,
        redirectTo: 'https://www.facebook.com/reel/1234567890/',
      ),
    });
    final result = await _repo(adapter).metaEmbed(link, 326);
    expect(
      result.html,
      contains(Uri.encodeQueryComponent('https://www.facebook.com/reel/1234567890')),
    );
    expect(adapter.requests.single.headers['User-Agent'], 'Chumme/1.0 (link preview)');
  });
}
