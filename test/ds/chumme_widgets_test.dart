import 'dart:io';

import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/ds/tokens.dart';
import 'package:chumme/ds/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child, {bool reduceMotion = false}) => MaterialApp(
  theme: buildChummeTheme(),
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  group('ChummeIconButton', () {
    testWidgets('taps, labels, and pads a 36dp button to a 48dp target', (tester) async {
      final semantics = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(
        _host(
          ChummeIconButton(
            icon: const Icon(Icons.mic),
            semanticLabel: 'Microphone',
            size: 36,
            onPressed: () => taps++,
          ),
        ),
      );
      await tester.tap(find.byType(ChummeIconButton));
      await tester.pumpAndSettle();

      expect(taps, 1);
      expect(tester.getSize(find.byType(ChummeIconButton)), const Size.square(48));
      expect(
        tester.getSemantics(find.byType(ChummeIconButton)),
        isSemantics(label: 'Microphone', isButton: true, isEnabled: true, hasTapAction: true),
      );
      semantics.dispose();
    });

    testWidgets('cross-fades when the glyph changes', (tester) async {
      Widget button(IconData icon) =>
          _host(ChummeIconButton(icon: Icon(icon), semanticLabel: 'Mic', onPressed: () {}));
      await tester.pumpWidget(button(Icons.mic));
      await tester.pumpWidget(button(Icons.mic_off));
      await tester.pump(ChummeMotion.state ~/ 2);
      // Both glyphs on screen mid-transition.
      expect(find.byIcon(Icons.mic), findsOneWidget);
      expect(find.byIcon(Icons.mic_off), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.mic), findsNothing);
    });
  });

  group('ChummeIconTile', () {
    testWidgets('decorative by default, labelled when asked', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(const ChummeIconTile(icon: Icon(Icons.music_note))));
      expect(find.bySemanticsLabel('Music'), findsNothing);

      await tester.pumpWidget(
        _host(const ChummeIconTile(icon: Icon(Icons.music_note), semanticLabel: 'Music')),
      );
      expect(find.bySemanticsLabel('Music'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('live pulse loops, and stops under reduced motion', (tester) async {
      await tester.pumpWidget(_host(const ChummeIconTile(icon: Icon(Icons.mic), live: true)));
      await tester.pump(ChummeMotion.pulse);
      expect(tester.hasRunningAnimations, isTrue);

      await tester.pumpWidget(
        _host(const ChummeIconTile(icon: Icon(Icons.mic), live: true), reduceMotion: true),
      );
      // Swapping the MediaQuery runs a one-off Scaffold animation; a loop
      // would still be going a second later.
      await tester.pump(const Duration(seconds: 1));
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('ChummeAvatar', () {
    test('initials from a name', () {
      expect(ChummeAvatar.initialsOf('kim jiwoo'), 'KJ');
      expect(ChummeAvatar.initialsOf('  Mina  '), 'M');
      expect(ChummeAvatar.initialsOf('Lee Ji Eun'), 'LJ');
      expect(ChummeAvatar.initialsOf(''), '');
    });

    testWidgets('shows initials with no photo, labelled by name', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(const ChummeAvatar(name: 'Kim Jiwoo')));
      expect(find.text('KJ'), findsOneWidget);
      expect(find.bySemanticsLabel('Kim Jiwoo'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('keeps the initials when the photo fails', (tester) async {
      // The disk cache asks path_provider where to keep files; there's no
      // plugin under test, so hand it a scratch directory.
      final dir = Directory.systemTemp.createTempSync('chumme_avatar_test');
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (_) async => dir.path,
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
        dir.deleteSync(recursive: true);
      });
      // flutter_test answers every HTTP request with 400.
      await tester.pumpWidget(
        _host(const ChummeAvatar(name: 'Kim Jiwoo', src: 'https://example.com/a.jpg')),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('KJ'), findsOneWidget);
    });

    testWidgets('ring does not change the footprint', (tester) async {
      await tester.pumpWidget(_host(const ChummeAvatar(initials: 'JK')));
      final plain = tester.getSize(find.byType(ChummeAvatar));
      await tester.pumpWidget(_host(const ChummeAvatar(initials: 'JK', ring: true)));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(ChummeAvatar)), plain);
    });

    testWidgets('photocard is 1.3× taller than wide', (tester) async {
      await tester.pumpWidget(
        _host(const ChummeAvatar(initials: 'JK', size: 100, frame: ChummeAvatarFrame.photocard)),
      );
      expect(tester.getSize(find.byType(ChummeAvatar)), const Size(100, 130));
    });
  });

  group('ChummeBadge', () {
    testWidgets('upper-cases every tone', (tester) async {
      await tester.pumpWidget(
        _host(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final tone in ChummeBadgeTone.values)
                ChummeBadge(label: 'Bias: Jiwoo', tone: tone, biasColor: Colors.cyan),
            ],
          ),
          reduceMotion: true,
        ),
      );
      expect(find.text('BIAS: JIWOO'), findsNWidgets(ChummeBadgeTone.values.length));
    });

    testWidgets('live dot pulses; reduced motion holds it', (tester) async {
      await tester.pumpWidget(
        _host(const ChummeBadge(label: 'Live · 128', tone: ChummeBadgeTone.live)),
      );
      await tester.pump(ChummeMotion.pulse);
      expect(tester.hasRunningAnimations, isTrue);

      await tester.pumpWidget(
        _host(
          const ChummeBadge(label: 'Live · 128', tone: ChummeBadgeTone.live),
          reduceMotion: true,
        ),
      );
      // Swapping the MediaQuery runs a one-off Scaffold animation; a loop
      // would still be going a second later.
      await tester.pump(const Duration(seconds: 1));
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('a new label cross-fades in', (tester) async {
      await tester.pumpWidget(_host(const ChummeBadge(label: 'Live · 128')));
      await tester.pumpWidget(_host(const ChummeBadge(label: 'Live · 131')));
      await tester.pump(ChummeMotion.state ~/ 2);
      expect(find.text('LIVE · 128'), findsOneWidget);
      expect(find.text('LIVE · 131'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('LIVE · 128'), findsNothing);
    });
  });

  group('ChummeGlassSurface', () {
    testWidgets('static surface is not a button', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(const ChummeGlassSurface(child: Text('Room'))));
      expect(tester.getSemantics(find.text('Room')), isSemantics(label: 'Room', isButton: false));
      semantics.dispose();
    });

    testWidgets('tappable surface merges its text into one button', (tester) async {
      final semantics = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(
        _host(
          ChummeGlassSurface(
            holo: true,
            onPressed: () => taps++,
            padding: const EdgeInsets.all(16),
            child: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [Text('Karaoke'), Text('Sing together')],
            ),
          ),
        ),
      );
      await tester.tap(find.byType(ChummeGlassSurface));
      await tester.pumpAndSettle();

      expect(taps, 1);
      expect(
        tester.getSemantics(find.byType(ChummeGlassSurface)),
        isSemantics(label: 'Karaoke\nSing together', isButton: true, hasTapAction: true),
      );
      semantics.dispose();
    });
  });
}
