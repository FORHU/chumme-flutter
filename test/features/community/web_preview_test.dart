import 'package:chumme/core/api/external_http.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/community/data/link_preview_repository.dart';
import 'package:chumme/features/community/data/room_message.dart';
import 'package:chumme/features/community/data/web_preview.dart';
import 'package:chumme/features/community/widgets/link_preview/web_link_card.dart';
import 'package:chumme/features/community/widgets/posts/post_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../support/fake_http.dart';

const _article = '''
<!doctype html><html><head>
<title>Fallback title</title>
<meta property="og:site_name" content="ABS-CBN">
<meta content="BTS tops Billboard&#39;s tour chart with record &#x24;586.3 million" property="og:title" />
<meta name="description" content="The group   broke the record &amp; more.">
<meta property='og:image' content='/images/bts.jpg'>
</head><body><meta property="og:title" content="not this one"></body></html>
''';

void main() {
  group('parseWebPreview', () {
    final at = Uri.parse('https://www.abs-cbn.com/entertainment/bts');

    test('reads Open Graph tags in any attribute order, decoded', () {
      final p = parseWebPreview(url: 'https://share.google/x', pageUrl: at, html: _article);
      expect(p.title, 'BTS tops Billboard\'s tour chart with record \$586.3 million');
      expect(p.description, 'The group broke the record & more.');
      expect(p.siteName, 'ABS-CBN');
      expect(p.host, 'abs-cbn.com', reason: 'where the share link landed, without www');
      expect(p.imageUrl, 'https://www.abs-cbn.com/images/bts.jpg', reason: 'relative resolved');
      expect(p.url, 'https://share.google/x', reason: 'the card opens the link as posted');
    });

    test('falls back to <title>, and an http image is asked for over https', () {
      final p = parseWebPreview(
        url: 'https://a.test',
        pageUrl: Uri.parse('https://a.test'),
        html:
            '<head><title> Hello &amp; welcome </title>'
            '<meta name="twitter:image" content="http://cdn.a.test/x.png"></head>',
      );
      expect(p.title, 'Hello & welcome');
      expect(p.imageUrl, 'https://cdn.a.test/x.png');
    });

    test('a page with nothing to say is bare', () {
      final p = parseWebPreview(
        url: 'https://a.test',
        pageUrl: Uri.parse('https://a.test'),
        html: '<html><body>hi</body></html>',
      );
      expect(p.isBare, isTrue);
    });
  });

  test('findWebLink skips videos the app plays itself', () {
    expect(
      findWebLink('watch https://youtu.be/dQw4w9WgXcQ then https://www.abs-cbn.com/a'),
      'https://www.abs-cbn.com/a',
    );
    expect(findWebLink('https://www.facebook.com/share/v/1CCXG1PwV4/'), isNull);
    expect(
      findWebLink('https://www.facebook.com/share/p/1Cju5DzB3P/'),
      'https://www.facebook.com/share/p/1Cju5DzB3P/',
      reason: 'a Facebook post is a page, not a video',
    );
    expect(findWebLink('no links here'), isNull);
  });

  group('LinkPreviewRepository.web', () {
    test('follows the share link and reads the page it lands on', () async {
      final http = FakeHttp({
        'GET share.google/KLAx': webPage(
          _article,
          redirectTo: 'https://www.abs-cbn.com/entertainment/bts',
        ),
      });
      final p = await LinkPreviewRepository(http.dio()).web('https://share.google/KLAx');
      expect(p!.host, 'abs-cbn.com');
      expect(p.imageUrl, 'https://www.abs-cbn.com/images/bts.jpg');
    });

    test('an unreachable page is null, so it retries; a refusal is a bare card', () async {
      final http = FakeHttp({'GET a.test/gone': reply(null, status: 404)});
      final repo = LinkPreviewRepository(http.dio());
      expect(await repo.web('https://down.test/x'), isNull);
      final bare = await repo.web('https://a.test/gone');
      expect(bare!.isBare, isTrue);
      expect(bare.host, 'a.test');
    });
  });

  group('Facebook posts', () {
    const share = 'https://www.facebook.com/share/p/1Cju5DzB3P/';
    const landed = 'https://www.facebook.com/story.php?story_fbid=1&id=2';

    test('are asked for as Chumme, and other sites as a browser', () async {
      final http = FakeHttp({
        'GET www.facebook.com/share/p/1Cju5DzB3P/': webPage(
          '<head><title>Someone - A post</title><meta property="og:title" content="Someone" />'
          '<meta property="og:description" content="A post" /></head>',
          redirectTo: landed,
        ),
        'GET a.test/x': webPage(_article),
      });
      final repo = LinkPreviewRepository(http.dio());
      final p = await repo.web(share);
      expect(p!.title, 'Someone');
      expect(p.description, 'A post');
      expect(p.url, share);
      expect(http.requests.last.headers['User-Agent'], 'Chumme/1.0 (link preview)');

      await repo.web('https://a.test/x');
      expect(http.requests.last.headers['User-Agent'], startsWith('Mozilla/5.0'));
    });

    test('a private post or a login page is bare', () {
      WebPreview parse(String at, String html) =>
          parseWebPreview(url: share, pageUrl: Uri.parse(at), html: html);
      const wall = '<head><meta property="og:title" content="Log in or sign up to view"></head>';
      expect(parse(landed, '<head><title>Facebook</title></head>').isBare, isTrue);
      expect(parse(share, wall).isBare, isTrue);
      expect(parse('https://www.facebook.com/login/?next=x', wall).isBare, isTrue);
    });

    test('isFacebookUrl is host-anchored', () {
      expect(isFacebookUrl('https://m.facebook.com/x'), isTrue);
      expect(isFacebookUrl('https://notfacebook.com/x'), isFalse);
      expect(isFacebookUrl('https://facebook.com.evil.test/x'), isFalse);
    });
  });

  group('in the feed', () {
    /// Lets the page lookup (real async, through Dio) land, then rebuilds.
    Future<void> settle(WidgetTester tester) async {
      // The request starts in the test's fake clock, so both clocks move.
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Widget host(Widget child, FakeHttp http) => ProviderScope(
      overrides: [externalDioProvider.overrideWithValue(http.dio())],
      child: MaterialApp(
        theme: buildChummeTheme(),
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );

    RoomMessage post(String content) => RoomMessage(
      id: 'p',
      content: content,
      createdAt: DateTime(2026),
      authorId: 'u2',
      author: const MessageAuthor(id: 'u2', username: 'chanelshin4'),
    );

    testWidgets('a shared article is its words and a card, not the brand tile', (tester) async {
      // No og:image: the image cache's plugin isn't there in widget tests.
      final http = FakeHttp({
        'GET www.abs-cbn.com/a': webPage(
          _article.replaceAll(RegExp("<meta property='og:image'[^>]*>"), ''),
        ),
      });
      await tester.pumpWidget(
        host(
          PostCard(
            post: post('BTS tops the chart https://www.abs-cbn.com/a'),
            currentUserId: 'me',
            onToggleLike: () {},
            onOpen: () {},
          ),
          http,
        ),
      );
      await settle(tester);

      expect(find.byType(WebLinkCard), findsOneWidget);
      expect(find.text('ABS-CBN'), findsOneWidget);
      expect(
        find.text('BTS tops Billboard\'s tour chart with record \$586.3 million'),
        findsOneWidget,
      );
      expect(find.textContaining('BTS tops the chart', findRichText: true), findsOneWidget);
    });

    testWidgets('a post that is only the link shows just the card', (tester) async {
      final http = FakeHttp({});
      await tester.pumpWidget(
        host(
          PostCard(
            post: post('https://www.facebook.com/share/p/1Cju5DzB3P/'),
            currentUserId: 'me',
            onToggleLike: () {},
            onOpen: () {},
          ),
          http,
        ),
      );
      await settle(tester);
      // Facebook wouldn't answer: the slim card names the site.
      expect(find.text('facebook.com'), findsOneWidget);
      expect(find.byIcon(PhosphorIconsFill.facebookLogo), findsOneWidget);
      expect(
        find.textContaining('share/p/1Cju5DzB3P', findRichText: true),
        findsOneWidget,
        reason: 'once, in the card',
      );
    });
  });
}
