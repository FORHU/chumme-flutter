import 'package:chumme/features/community/data/link_preview_repository.dart';
import 'package:chumme/features/community/data/meta_embed.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';

LinkPreviewRepository _repo(FakeHttp http) => LinkPreviewRepository(http.dio());

void main() {
  test('a tt.site share link expands to a photo post, never a playable id', () async {
    final http = FakeHttp({
      'HEAD www.tt.site/t/ZSgS1kEfR/': reply(
        null,
        redirectTo: 'https://www.tiktok.com/@someone/photo/7695943040606670088?_r=1&_t=x',
      ),
      'GET www.tiktok.com/oembed': reply({
        'title': 'balita',
        'author_name': 'someone',
        'thumbnail_url': 'https://p16.tiktokcdn.com/x.jpg',
        'embed_product_id': '7695943040606670088',
      }),
    });
    final preview = await _repo(http).tiktok('https://www.tt.site/t/ZSgS1kEfR/');
    expect(preview.isPhoto, isTrue);
    expect(preview.videoId, isNull);
    expect(preview.thumbnailUrl, isNotNull);
    expect(preview.resolved, isTrue);
    // Tracking from the redirect isn't passed on to oEmbed.
    expect(
      http.requests.last.queryParameters['url'],
      'https://www.tiktok.com/@someone/photo/7695943040606670088',
    );
  });

  test('a rate-limited TikTok lookup is not resolved, so it gets retried', () async {
    final http = FakeHttp({'GET www.tiktok.com/oembed': reply(null, status: 429)});
    final preview = await _repo(http).tiktok('https://www.tiktok.com/@a/video/7234567890123456789');
    expect(preview.videoId, '7234567890123456789');
    expect(preview.resolved, isFalse);
  });

  test('YouTube: answers, permanent misses, and offline', () async {
    final ok = FakeHttp({
      'GET www.youtube.com/oembed': reply({'title': 'Song', 'author_name': 'Band'}),
    });
    expect((await _repo(ok).youtube('dQw4w9WgXcQ'))?.title, 'Song');

    final gone = FakeHttp({'GET www.youtube.com/oembed': reply(null, status: 404)});
    final missing = await _repo(gone).youtube('dQw4w9WgXcQ');
    expect(missing, isNotNull); // an answer: kept, not retried
    expect(missing!.title, isNull);

    expect(await _repo(FakeHttp({})).youtube('dQw4w9WgXcQ'), isNull); // offline: retried
  });

  test('Instagram rate limits are told apart from unavailable posts', () async {
    final link = parseMetaLink('https://www.instagram.com/reel/DesNEknzy5h/')!;
    final limited = FakeHttp({
      'GET graph.facebook.com/v25.0/instagram_oembed': reply({
        'error': {'code': 4},
      }, status: 400),
    });
    expect((await _repo(limited).metaEmbed(link, 326)).failure, MetaEmbedFailure.rateLimited);

    final ok = FakeHttp({
      'GET graph.facebook.com/v25.0/instagram_oembed': reply({
        'html': '<blockquote class="instagram-media"></blockquote>',
      }),
    });
    expect((await _repo(ok).metaEmbed(link, 326)).html, contains('instagram-media'));
  });

  test('a Facebook share link is resolved before building the plugin', () async {
    final link = parseMetaLink('https://www.facebook.com/share/r/AbCdE12345/')!;
    final http = FakeHttp({
      'HEAD www.facebook.com/share/r/AbCdE12345/': reply(
        null,
        redirectTo: 'https://www.facebook.com/reel/1234567890/',
      ),
    });
    final result = await _repo(http).metaEmbed(link, 326);
    expect(
      result.html,
      contains(Uri.encodeQueryComponent('https://www.facebook.com/reel/1234567890')),
    );
    expect(http.requests.single.headers['User-Agent'], 'Chumme/1.0 (link preview)');
  });
}
