import 'package:chumme/core/api/external_http.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/community/data/link_preview.dart';
import 'package:chumme/features/community/data/meta_embed.dart';
import 'package:chumme/features/community/data/room_message.dart';
import 'package:chumme/features/community/widgets/chat_message_bubble.dart';
import 'package:chumme/features/community/widgets/link_preview/message_body.dart';
import 'package:chumme/features/community/widgets/link_preview/tiktok_player.dart';
import 'package:chumme/features/community/widgets/link_preview/video_card_frame.dart';
import 'package:chumme/features/community/widgets/posts/post_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_webview.dart';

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

    test('the Facebook player fills the width it is given', () {
      final reel = parseMetaLink('https://www.facebook.com/reel/1234567890')!;
      final html = facebookVideoHtml(reel);
      expect(html, contains('data-href="https://www.facebook.com/reel/1234567890"'));
      expect(html, contains('data-width="auto"'));
    });
  });

  group('card size', () {
    setUp(FakeWebViewPlatform.install);

    const phone = Size(411, 890);
    const tikTokPhoto = 'https://www.tiktok.com/@x/photo/7300000000000000000';
    const tikTokVideo = 'https://www.tiktok.com/@x/video/7234567890123456789';

    RoomMessage message(String content) => RoomMessage(
      id: 'm',
      content: content,
      createdAt: DateTime(2026, 12, 19),
      authorId: 'u2',
      author: const MessageAuthor(id: 'u2', username: 'chanelshin4'),
    );

    Widget feedPost(String url) =>
        PostCard(post: message(url), currentUserId: 'me', onToggleLike: () {}, onOpen: () {});

    Future<void> show(WidgetTester tester, Widget child, {Size window = phone}) async {
      tester.view
        ..physicalSize = window
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [externalDioProvider.overrideWithValue(FakeHttp({}).dio())],
          child: MaterialApp(
            theme: buildChummeTheme(),
            home: Scaffold(body: SingleChildScrollView(child: child)),
          ),
        ),
      );
      // Lets the preview lookup fail and the player take its slot.
      await tester.pump(const Duration(seconds: 1));
    }

    /// The placeholder's media area, as laid out.
    Size media(WidgetTester tester) => tester.getSize(
      find.descendant(of: find.byType(VideoCardFrame), matching: find.byType(AnimatedContainer)),
    );

    testWidgets('TikTok is 9:16 and runs edge to edge in the feed', (tester) async {
      await show(tester, feedPost(tikTokPhoto));
      expect(media(tester), const Size(411, 731));
    });

    testWidgets('the live TikTok player is the size of its placeholder', (tester) async {
      await show(tester, feedPost(tikTokVideo));
      expect(tester.getSize(find.byType(TikTokPlayer)), const Size(411, 731));
    });

    testWidgets("on the post's own page a tall video leaves room for comments", (tester) async {
      await show(
        tester,
        PostBody(post: message(tikTokPhoto), currentUserId: 'me', maxMediaHeight: 445),
      );
      expect(media(tester), const Size(250, 444));
    });

    testWidgets('words under an edge-to-edge TikTok keep their inset', (tester) async {
      await show(tester, feedPost('so good $tikTokPhoto'));
      expect(media(tester), const Size(411, 731));
      expect(tester.getTopLeft(find.textContaining('so good', findRichText: true)).dx, 16);
    });

    testWidgets('YouTube, Facebook and Instagram videos run edge to edge', (tester) async {
      for (final (url, size) in const [
        ('https://youtube.com/shorts/dQw4w9WgXcQ', Size(411, 731)),
        ('https://youtu.be/dQw4w9WgXcQ', Size(411, 231)),
        ('https://www.facebook.com/reel/1234567890', Size(411, 731)),
        ('https://www.facebook.com/watch/?v=1234567890', Size(411, 231)),
        ('https://www.instagram.com/reel/DesNEknzy5h/', Size(411, 731)),
        ('https://www.instagram.com/tv/DesNEknzy5h/', Size(411, 231)),
        ('https://www.instagram.com/p/DesNEknzy5h/', Size(361, 203)),
      ]) {
        await show(tester, feedPost(url));
        expect(media(tester), size, reason: url);
        await tester.pumpWidget(const SizedBox());
      }
      // How long the YouTube player waits for a page that never answers here.
      await tester.pump(const Duration(seconds: 31));
    });

    const reel = 'https://www.instagram.com/reel/DesNEknzy5h/';

    testWidgets('a live Reel fills the feed, autoplays, then pauses on scroll', (tester) async {
      final web = FakeWebViewPlatform.install();
      await show(tester, Column(children: [feedPost(reel), const SizedBox(height: 1000)]));
      final page = web.controllers.single;
      expect(page.url.toString(), '${reel}embed/');
      page.finishPage();
      expect(page.scripts.single, contains('video.play()'));
      page
        ..post({'type': 'height', 'value': 722})
        ..post({'type': 'rendered'});
      await tester.pumpAndSettle();
      expect(media(tester), const Size(411, 722));
      await tester.pump(const Duration(milliseconds: 400));
      expect(page.scripts.last, contains("instagramCommand('play')"));
      page.post({'type': 'playing'});
      await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -650));
      await tester.pumpAndSettle();
      expect(page.scripts.last, contains("instagramCommand('pause')"));
    });

    testWidgets('a rendered Reel still leaves space for comments', (tester) async {
      final web = FakeWebViewPlatform.install();
      await show(tester, PostBody(post: message(reel), currentUserId: 'me', maxMediaHeight: 445));
      web.controllers.single
        ..post({'type': 'height', 'value': 616})
        ..post({'type': 'rendered'});
      await tester.pumpAndSettle();
      expect(media(tester).height, 445);
      expect(tester.takeException(), isNull);
    });

    testWidgets('TikTok fits the screen it is on', (tester) async {
      for (final (window, size) in const [
        (Size(360, 800), Size(360, 640)),
        // Short phones: no smaller than it used to be.
        (Size(320, 568), Size(271, 482)),
        // Wider than tall: the height still decides.
        (Size(890, 411), Size(196, 348)),
      ]) {
        await show(tester, feedPost(tikTokPhoto), window: window);
        expect(media(tester), size, reason: '$window');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('TikTok shrinks to a narrower parent without overflowing', (tester) async {
      // A discussion: the list's own padding around the message card.
      await show(
        tester,
        Padding(
          padding: const EdgeInsets.all(16),
          child: ChatMessageBubble(message: message(tikTokPhoto), isOwn: false),
        ),
        window: const Size(360, 800),
      );
      expect(media(tester), const Size(278, 494));
      await tester.pumpWidget(const SizedBox());

      await show(
        tester,
        const SizedBox(
          width: 180,
          child: MessageBody(messageId: 'm', content: tikTokPhoto, isOwn: false, style: null),
        ),
      );
      expect(media(tester), const Size(180, 320));
      expect(tester.takeException(), isNull);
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
