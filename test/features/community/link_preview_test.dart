import 'package:chumme/features/community/data/link_preview.dart';
import 'package:chumme/features/community/data/meta_embed.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('splitMessageByLinks', () {
    test('splits text and links in order, trimming sentence punctuation', () {
      final segments = splitMessageByLinks('watch https://youtu.be/dQw4w9WgXcQ, so good!');
      expect(segments.map((s) => (s is LinkSegment, s.value)), [
        (false, 'watch '),
        (true, 'https://youtu.be/dQw4w9WgXcQ'),
        (false, ', so good!'),
      ]);
    });

    test('keeps a balanced closing paren', () {
      expect(
        trimTrailingPunctuation('https://en.wikipedia.org/wiki/Foo_(bar))'),
        'https://en.wikipedia.org/wiki/Foo_(bar)',
      );
    });

    test('plain text is one segment', () {
      expect(splitMessageByLinks('manila here').single.value, 'manila here');
    });
  });

  group('YouTube', () {
    test('watch, short link, embed and Shorts', () {
      expect(parseYouTubeLink('https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=1'), (
        videoId: 'dQw4w9WgXcQ',
        isShort: false,
      ));
      expect(parseYouTubeLink('https://youtu.be/dQw4w9WgXcQ?si=x')?.videoId, 'dQw4w9WgXcQ');
      expect(parseYouTubeLink('https://m.youtube.com/embed/dQw4w9WgXcQ')?.videoId, 'dQw4w9WgXcQ');
      expect(parseYouTubeLink('https://youtube.com/shorts/dQw4w9WgXcQ')?.isShort, isTrue);
    });

    test('host-anchored: lookalikes and other sites do not match', () {
      expect(parseYouTubeLink('https://youtuXbe/dQw4w9WgXcQ'), isNull);
      expect(parseYouTubeLink('https://example.com/?v=dQw4w9WgXcQ'), isNull);
    });
  });

  group('TikTok', () {
    test('video URLs carry their id; share links need expanding', () {
      const id = '7234567890123456789';
      expect(parseTikTokId('https://www.tiktok.com/@someone/video/$id?lang=en'), id);
      expect(parseTikTokId('https://www.tiktok.com/embed/v2/$id'), id);
      expect(parseTikTokId('https://vt.tiktok.com/ZSabc123/'), isNull);
      expect(isTikTokShortLink('https://vt.tiktok.com/ZSabc123/'), isTrue);
      expect(videoPlatformOf('https://vm.tiktok.com/ZMabc/'), VideoPlatform.tiktok);
    });

    test('tt.site share links and photo posts get a card (from the chat screenshot)', () {
      expect(isTikTokShortLink('https://www.tt.site/t/ZSgS1kEfR/'), isTrue);
      expect(findPreviewableLink('https://www.tt.site/t/ZSgS1kEfR/'), isNotNull);
      const photo = 'https://www.tiktok.com/@balita.ngayon2026/photo/7695943040606670088';
      expect(isTikTokPhoto(photo), isTrue);
      expect(parseTikTokId(photo), isNull); // not playable inline
      expect(videoPlatformOf(photo), VideoPlatform.tiktok);
    });

    test('the resting player holds the first frame; a tapped one plays at once', () {
      const id = '7234567890123456789';
      final resting = Uri.parse(tiktokPlayerUrl(id, autoplay: false));
      expect(resting.path, '/player/v1/$id');
      expect(resting.queryParameters['autoplay'], '0');
      expect(Uri.parse(tiktokPlayerUrl(id)).queryParameters['autoplay'], '1');
    });
  });

  group('Instagram / Facebook', () {
    test('the reel link from the chat screenshot gets a card, tracking dropped', () {
      const pasted = 'https://www.instagram.com/reel/DesNEknzy5h/?cplk=NHFrdHNiOGF4aWQ3';
      final link = parseMetaLink(pasted)!;
      expect(link.platform, MetaPlatform.instagram);
      expect(link.isReel, isTrue);
      expect(link.canonicalUrl, 'https://www.instagram.com/reel/DesNEknzy5h/');
      expect(findPreviewableLink(pasted), pasted);
    });

    test('posts, usernames in the path, and share links', () {
      final post = parseMetaLink('https://instagram.com/someuser/p/Cabc123/')!;
      expect((post.isVideo, post.label), (false, 'Instagram post'));
      // /share/ carries a share code, not a shortcode: left as plain text.
      expect(parseMetaLink('https://www.instagram.com/share/reel/BAabc123/'), isNull);
    });

    test('Facebook reels, watch, page videos and share links', () {
      expect(
        parseMetaLink('https://m.facebook.com/reel/1234567890')!.canonicalUrl,
        'https://www.facebook.com/reel/1234567890',
      );
      expect(
        parseMetaLink('https://www.facebook.com/watch/?v=1234567890')!.canonicalUrl,
        'https://www.facebook.com/watch/?v=1234567890',
      );
      expect(
        parseMetaLink('https://www.facebook.com/somepage/videos/1234567890/')!.label,
        'Facebook video',
      );
      final share = parseMetaLink('https://www.facebook.com/share/r/AbCdE12345/')!;
      expect((share.isShortLink, share.isReel), (true, true));
      expect(parseMetaLink('https://fb.watch/abcDEF123/')!.isShortLink, isTrue);
    });

    test('a share redirect resolves directly or through a login page', () {
      expect(
        facebookLinkFromRedirect('https://www.facebook.com/reel/1234567890/?s=x')?.canonicalUrl,
        'https://www.facebook.com/reel/1234567890',
      );
      expect(
        facebookLinkFromRedirect(
          'https://www.facebook.com/login/?next=https%3A%2F%2Fwww.facebook.com%2Fwatch%2F%3Fv%3D987654321',
        )?.canonicalUrl,
        'https://www.facebook.com/watch/?v=987654321',
      );
      expect(facebookLinkFromRedirect('https://www.facebook.com/'), isNull);
    });

    test('the Facebook plugin is sized by orientation', () {
      final reel = parseMetaLink('https://www.facebook.com/reel/1234567890')!;
      final html = facebookPluginHtml(reel, 326);
      expect(html, contains('width="326"'));
      expect(html, contains('height="580"')); // 326 × 16/9
    });
  });

  test('only the first previewable link gets a card', () {
    expect(
      findPreviewableLink(
        'see https://example.com and https://youtu.be/dQw4w9WgXcQ then https://vt.tiktok.com/ZSa/',
      ),
      'https://youtu.be/dQw4w9WgXcQ',
    );
    expect(findPreviewableLink('just https://example.com'), isNull);
  });
}
