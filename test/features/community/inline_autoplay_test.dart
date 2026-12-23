import 'package:chumme/features/community/data/meta_embed.dart';
import 'package:chumme/features/community/providers/inline_video.dart';
import 'package:chumme/features/community/widgets/inline_autoplay.dart';
import 'package:chumme/features/community/widgets/link_preview/meta_embed_player.dart';
import 'package:chumme/features/community/widgets/link_preview/tiktok_player.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_webview.dart';

void main() {
  group('a feed of linked videos', () {
    late ProviderContainer container;
    late Map<String, VoidCallback> holds;
    late ScrollController scroll;

    /// Four 500-tall videos in an 800x600 window, one after the other.
    Future<void> show(WidgetTester tester, {bool reduceMotion = false}) async {
      holds = {};
      scroll = ScrollController();
      addTearDown(scroll.dispose);
      container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
              child: child!,
            ),
            home: Scaffold(
              body: ListView(
                controller: scroll,
                children: [
                  for (final id in ['a', 'b', 'c', 'd'])
                    InlineAutoplay(
                      messageId: id,
                      builder: (context, {required autoplaying, required hold}) {
                        holds[id] = hold;
                        return SizedBox(
                          height: 500,
                          child: Text(autoplaying ? '$id plays' : '$id rests'),
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    Future<void> scrollTo(WidgetTester tester, double offset, {bool settle = true}) async {
      scroll.jumpTo(offset);
      await tester.pump();
      await tester.pump(settle ? InlineAutoplay.settleDelay : const Duration(milliseconds: 100));
      await tester.pump();
    }

    Set<String> playing(WidgetTester tester) => {
      for (final id in ['a', 'b', 'c', 'd'])
        if (find.text('$id plays').evaluate().isNotEmpty) id,
    };

    testWidgets('only the one most in view plays, and stops once scrolled away', (tester) async {
      await show(tester);
      await scrollTo(tester, 0);
      expect(playing(tester), {'a'});

      await scrollTo(tester, 500);
      expect(playing(tester), {'b'});
    });

    testWidgets('one flung past never starts', (tester) async {
      await show(tester);
      await scrollTo(tester, 500, settle: false);
      expect(playing(tester), isEmpty);
      await scrollTo(tester, 1000);
      expect(playing(tester), {'c'});
    });

    testWidgets('one that ended stays put until scrolled away and back', (tester) async {
      await show(tester);
      await scrollTo(tester, 0);
      holds['a']!();
      await tester.pump(const Duration(seconds: 1));
      expect(playing(tester), isEmpty);

      await scrollTo(tester, 500);
      await scrollTo(tester, 0);
      expect(playing(tester), {'a'});
    });

    testWidgets('a video started by hand comes first, until it is out of sight', (tester) async {
      await show(tester);
      await scrollTo(tester, 400);
      expect(playing(tester), {'b'});

      container.read(inlineVideoProvider.notifier).play('a');
      await tester.pump();
      expect(playing(tester), isEmpty);

      await scrollTo(tester, 500);
      expect(container.read(inlineVideoProvider), isNull);
      expect(playing(tester), {'b'});
    });

    testWidgets('nothing plays under a page opened over the feed', (tester) async {
      await show(tester);
      await scrollTo(tester, 0);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
      await tester.pumpAndSettle();
      expect(container.read(videoAutoplayProvider), isNull);

      navigator.pop();
      await tester.pumpAndSettle();
      await tester.pump(InlineAutoplay.settleDelay);
      await tester.pump();
      expect(playing(tester), {'a'});
    });

    testWidgets('reduce-motion users get still videos', (tester) async {
      await show(tester, reduceMotion: true);
      await scrollTo(tester, 0);
      expect(playing(tester), isEmpty);
    });
  });

  group('the players', () {
    late FakeWebViewPlatform web;
    late List<String> events;
    setUp(() {
      web = FakeWebViewPlatform.install();
      events = [];
    });
    FakeWebViewController page() => web.controllers.single;

    Future<void> tiktok(WidgetTester tester, {bool active = false, bool silenced = false}) =>
        tester.pumpWidget(
          TikTokPlayer(
            videoId: '7234567890123456789',
            autoplay: false,
            active: active,
            silenced: silenced,
            onPlaying: () => events.add('playing'),
            onEnded: () => events.add('ended'),
          ),
        );
    void state(int value) => page().post({'type': 'onStateChange', 'value': value});

    testWidgets('TikTok rests until its turn, then loads playing and unmutes', (tester) async {
      await tiktok(tester);
      expect(page().html, contains('autoplay=0'));
      page().post({'type': 'wrapperReady'});
      expect(page().scripts, isEmpty);

      await tiktok(tester, active: true);
      expect(page().scripts.single, allOf(contains('ttLoad'), contains('autoplay=1')));

      page().post({'type': 'onPlayerReady'});
      state(1);
      expect(page().scripts.last, contains('unMute'));
      expect(events, isEmpty, reason: 'nobody pressed play');

      await tiktok(tester);
      expect(page().scripts.last, contains('pause'));
      state(2);
      await tiktok(tester, active: true);
      expect(page().scripts.last, contains('play'));
      expect(web.controllers, hasLength(1));
    });

    testWidgets('TikTok scrolled away while loading is paused as it starts', (tester) async {
      await tiktok(tester);
      page().post({'type': 'wrapperReady'});
      await tiktok(tester, active: true);
      await tiktok(tester);
      page().post({'type': 'onPlayerReady'});
      state(1);
      expect(page().scripts.last, contains('pause'));
      expect(events, isEmpty);
    });

    testWidgets('TikTok started by hand says so; a stall does not unmute it', (tester) async {
      await tiktok(tester);
      page().post({'type': 'wrapperReady'});
      page().post({'type': 'onPlayerReady'});
      state(1);
      state(3);
      state(1);
      expect(events, ['playing']);
      expect(page().scripts, isEmpty);
    });

    testWidgets('TikTok whose turn comes under a voice note waits for it', (tester) async {
      await tiktok(tester, silenced: true);
      page().post({'type': 'wrapperReady'});
      await tiktok(tester, active: true, silenced: true);
      expect(page().scripts, isEmpty);
      await tiktok(tester, active: true);
      expect(page().scripts.last, contains('ttLoad'));
    });

    Future<void> facebook(WidgetTester tester, {bool active = false}) => tester.pumpWidget(
      MetaEmbedView(
        link: parseMetaLink('https://www.facebook.com/reel/1234567890')!,
        html: facebookVideoHtml(parseMetaLink('https://www.facebook.com/reel/1234567890')!),
        active: active,
        onRendered: () {},
        onHeight: (_) {},
        onFailed: () {},
        onPlaying: () => events.add('playing'),
        onEnded: () => events.add('ended'),
      ),
    );

    testWidgets('Facebook plays once ready, and pauses when its turn is over', (tester) async {
      await facebook(tester, active: true);
      expect(page().html, contains('connect.facebook.net'));
      expect(page().baseUrl, isNot(contains('facebook')), reason: 'never claims Meta’s origin');
      expect(page().scripts, isEmpty);

      page().post({'type': 'rendered'});
      expect(page().scripts.single, contains("fbCommand('play')"));
      page().post({'type': 'playing'});
      expect(events, isEmpty);

      await facebook(tester);
      expect(page().scripts.last, contains("fbCommand('pause')"));
      page().post({'type': 'paused'});
      page().post({'type': 'playing'});
      expect(events, ['playing'], reason: 'this time the viewer pressed play');
      page().post({'type': 'ended'});
      expect(events, ['playing', 'ended']);
    });

    testWidgets('a Reel loading in the background waits, and a manual pause sticks', (
      tester,
    ) async {
      await tester.pumpWidget(
        MetaEmbedView(
          link: parseMetaLink('https://www.instagram.com/reel/DesNEknzy5h/')!,
          active: true,
          onRendered: () {},
          onHeight: (_) {},
          onFailed: () => fail('Reel failed'),
        ),
      );
      void hide() {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      }

      void show() {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      }

      hide();
      page().post({'type': 'rendered'});
      expect(page().scripts, isEmpty);
      show();
      expect(page().scripts.single, contains("instagramCommand('play')"));
      page()
        ..post({'type': 'playing'})
        ..post({'type': 'paused'});
      hide();
      show();
      expect(page().scripts.last, contains("instagramCommand('pause')"));
    });

    testWidgets('leaving the app pauses; coming back resumes', (tester) async {
      await facebook(tester, active: true);
      page()
        ..post({'type': 'rendered'})
        ..post({'type': 'playing'});
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      expect(page().scripts.last, contains("fbCommand('pause')"));
      page().post({'type': 'paused'});
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      expect(page().scripts.last, contains("fbCommand('play')"));
    });
  });
}
