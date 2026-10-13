import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/ds/tokens.dart';
import 'package:chumme/ds/widgets/widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

Widget _host(Widget child, {bool reduceMotion = false}) => MaterialApp(
  theme: buildChummeTheme(),
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  group('ChummeListCard', () {
    testWidgets('tappable row gets a chevron and reads as one button', (tester) async {
      final semantics = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(
        _host(
          ChummeListCard(title: 'My Recordings', subtitle: 'Your takes', onPressed: () => taps++),
        ),
      );
      expect(find.byIcon(PhosphorIconsBold.caretRight), findsOneWidget);

      await tester.tap(find.byType(ChummeListCard));
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(
        tester.getSemantics(find.byType(ChummeListCard)),
        isSemantics(label: 'My Recordings\nYour takes', isButton: true, hasTapAction: true),
      );
      semantics.dispose();
    });

    testWidgets('static row has no chevron; trailing replaces it', (tester) async {
      await tester.pumpWidget(_host(const ChummeListCard(title: 'Static')));
      expect(find.byIcon(PhosphorIconsBold.caretRight), findsNothing);

      await tester.pumpWidget(
        _host(ChummeListCard(title: 'Row', trailing: const Text('NEW'), onPressed: () {})),
      );
      expect(find.byIcon(PhosphorIconsBold.caretRight), findsNothing);
      expect(find.text('NEW'), findsOneWidget);
    });

    testWidgets('chevron nudges while pressed', (tester) async {
      await tester.pumpWidget(_host(ChummeListCard(title: 'Row', onPressed: () {})));
      double nudge() => tester
          .widget<Transform>(
            find
                .ancestor(
                  of: find.byIcon(PhosphorIconsBold.caretRight),
                  matching: find.byType(Transform),
                )
                .first,
          )
          .transform
          .getTranslation()
          .x;
      expect(nudge(), 0);

      final gesture = await tester.startGesture(tester.getCenter(find.byType(ChummeListCard)));
      // Tap-down lands after Flutter's press timeout, then the dip runs.
      await tester.pump(kPressTimeout);
      await tester.pump(ChummeMotion.press);
      expect(nudge(), closeTo(3, 0.01));

      await gesture.up();
      await tester.pumpAndSettle();
      expect(nudge(), 0);
    });
  });

  group('ChummeFeatureCard', () {
    testWidgets('is at least 160 tall', (tester) async {
      await tester.pumpWidget(
        _host(const SizedBox(width: 180, child: ChummeFeatureCard(title: 'Music Playlist'))),
      );
      expect(tester.getSize(find.byType(ChummeFeatureCard)).height, ChummeFeatureCard.minHeight);
    });

    testWidgets('side by side in IntrinsicHeight: equal heights, text pinned low', (tester) async {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 360,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Expanded(
                    child: ChummeFeatureCard(
                      icon: ChummeIconTile(icon: Icon(Icons.music_note), size: 52),
                      title: 'Music Playlist',
                      subtitle: 'Browse songs',
                    ),
                  ),
                  const SizedBox(width: ChummeSpace.s3),
                  Expanded(
                    child: ChummeFeatureCard(
                      icon: const ChummeIconTile(icon: Icon(Icons.mic), size: 52),
                      title: 'My Recordings',
                      subtitle: 'Your takes',
                      footer: Container(height: 80, color: Colors.black),
                      onPressed: () {},
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final cards = find.byType(ChummeFeatureCard);
      expect(tester.getSize(cards.at(0)).height, tester.getSize(cards.at(1)).height);
      // The shorter card's text sits near its bottom, not under its icon.
      final cardBottom = tester.getRect(cards.at(0)).bottom;
      expect(tester.getRect(find.text('Browse songs')).bottom, greaterThan(cardBottom - 40));
    });

    testWidgets('lays out in a scroll view without overflow', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildChummeTheme(),
          home: Scaffold(
            body: ListView(
              children: const [ChummeFeatureCard(title: 'A', subtitle: 'B')],
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('ChummeAmbientBackground', () {
    testWidgets('fills, ignores taps, and lets the child receive them', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 300,
            height: 600,
            child: ChummeAmbientBackground(
              child: Center(
                child: TextButton(onPressed: () => taps++, child: const Text('Go')),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(ChummeAmbientBackground)), const Size(300, 600));
      await tester.tap(find.text('Go'));
      expect(taps, 1);
    });

    testWidgets('entrance settles; drift loops; reduced motion holds still', (tester) async {
      await tester.pumpWidget(_host(const ChummeAmbientBackground()));
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);

      await tester.pumpWidget(_host(const ChummeAmbientBackground(drift: true)));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.hasRunningAnimations, isTrue);

      await tester.pumpWidget(
        _host(const ChummeAmbientBackground(drift: true), reduceMotion: true),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('ChummeSparkle', () {
    testWidgets('twinkles by default; static when off or reduced', (tester) async {
      await tester.pumpWidget(_host(const ChummeSparkle()));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.hasRunningAnimations, isTrue);
      expect(tester.getSize(find.byType(ChummeSparkle)), const Size.square(16));

      await tester.pumpWidget(_host(const ChummeSparkle(twinkle: false)));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('ChummeWaveform', () {
    testWidgets('RN size: 9 bars of 3 with 3 gaps, 34 tall', (tester) async {
      await tester.pumpWidget(_host(const ChummeWaveform()));
      expect(tester.getSize(find.byType(ChummeWaveform)), const Size(9 * 3 + 8 * 3, 34));
    });

    testWidgets('bounces while playing and settles when stopped', (tester) async {
      await tester.pumpWidget(_host(const ChummeWaveform(playing: true)));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.hasRunningAnimations, isTrue);

      await tester.pumpWidget(_host(const ChummeWaveform()));
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('reduced motion never bounces', (tester) async {
      await tester.pumpWidget(_host(const ChummeWaveform(playing: true), reduceMotion: true));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.hasRunningAnimations, isFalse);
    });
  });
}
