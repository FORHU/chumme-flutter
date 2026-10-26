// Golden images of the design system, in the app's real fonts (see
// flutter_test_config.dart). After a deliberate visual change, regenerate with:
//
//   flutter test --update-goldens test/ds/golden
//
// and look at the diff in the PNGs before committing. Text antialiasing
// differs between Windows, macOS and Linux, so compare on the OS the goldens
// were made on; elsewhere run `flutter test --exclude-tags golden`.
@Tags(['golden'])
library;

import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/ds/tokens.dart';
import 'package:chumme/ds/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

// 2x, so hairlines and the glass highlight show as they do on a phone.
const _dpr = 2.0;

// A phone's width; each golden picks its own height.
const _width = 360.0;

/// Pumps [child] centred on the app background and compares the screen with
/// `goldens/<name>.png`.
///
/// Reduced motion holds every loop (live dot, pulse, drift, twinkle) still, so
/// the picture doesn't depend on when it's taken. Pass [settle] false for a
/// spinner, which never settles; one fixed pump is just as repeatable.
Future<void> _golden(
  WidgetTester tester,
  String name,
  Widget child, {
  double height = 240,
  Widget? bottomNav,
  double textScale = 1,
  bool settle = true,
}) async {
  tester.view
    ..physicalSize = const Size(_width, 0) * _dpr + Offset(0, height * _dpr)
    ..devicePixelRatio = _dpr;
  tester.platformDispatcher
    ..accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true)
    ..textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);

  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildChummeTheme(),
      home: Scaffold(
        body: Center(
          child: Padding(padding: const EdgeInsets.all(ChummeSpace.s4), child: child),
        ),
        bottomNavigationBar: bottomNav,
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 500));
  }
  await expectLater(find.byType(Scaffold), matchesGoldenFile('goldens/$name.png'));
}

Widget _column(List<Widget> children) =>
    Column(mainAxisSize: MainAxisSize.min, spacing: ChummeSpace.s3, children: children);

Widget _row(List<Widget> children) =>
    Row(mainAxisAlignment: MainAxisAlignment.center, spacing: ChummeSpace.s3, children: children);

const _navItems = [
  ChummeBottomNavItem(icon: Icons.public_outlined, selectedIcon: Icons.public, label: 'Circles'),
  ChummeBottomNavItem(
    icon: Icons.sports_soccer_outlined,
    selectedIcon: Icons.sports_soccer,
    label: 'Sports',
  ),
  ChummeBottomNavItem(icon: Icons.mic_none, selectedIcon: Icons.mic, label: 'Collab'),
  ChummeBottomNavItem(icon: Icons.person_outline, selectedIcon: Icons.person, label: 'Profile'),
];

void main() {
  testWidgets('ChummeButton: variants and sizes', (tester) async {
    await _golden(
      tester,
      'button_variants',
      height: 280,
      _column([
        for (final size in ChummeButtonSize.values)
          _row([
            for (final variant in ChummeButtonVariant.values)
              ChummeButton(label: 'Join', variant: variant, size: size, onPressed: () {}),
          ]),
      ]),
    );
  });

  testWidgets('ChummeButton: disabled and loading', (tester) async {
    await _golden(
      tester,
      'button_states',
      height: 320,
      settle: false,
      _column([
        _row([
          for (final variant in ChummeButtonVariant.values)
            ChummeButton(label: 'Join', variant: variant, onPressed: null),
        ]),
        for (final variant in ChummeButtonVariant.values)
          ChummeButton(label: 'Join', variant: variant, loading: true, onPressed: () {}),
      ]),
    );
  });

  testWidgets('ChummeIconButton and ChummeIconTile', (tester) async {
    await _golden(
      tester,
      'icons',
      height: 220,
      _column([
        _row([
          for (final tone in ChummeIconButtonTone.values) ...[
            ChummeIconButton(
              icon: const Icon(PhosphorIconsRegular.microphone),
              semanticLabel: 'Microphone',
              tone: tone,
              onPressed: () {},
            ),
            ChummeIconButton(
              icon: const Icon(PhosphorIconsRegular.microphone),
              semanticLabel: 'Microphone',
              tone: tone,
              size: 36,
              onPressed: null,
            ),
          ],
        ]),
        _row(const [
          ChummeIconTile(icon: Icon(PhosphorIconsFill.musicNotes), size: 44),
          ChummeIconTile(icon: Icon(PhosphorIconsFill.musicNotes)),
          ChummeIconTile(icon: Icon(PhosphorIconsFill.microphone), live: true),
        ]),
      ]),
    );
  });

  testWidgets('ChummeBadge: every tone', (tester) async {
    await _golden(
      tester,
      'badges',
      height: 280,
      _column([
        for (final tone in ChummeBadgeTone.values)
          ChummeBadge(label: 'Bias: Kim Jiwoo', tone: tone, biasColor: Colors.cyan),
        const ChummeBadge(label: 'New', icon: Icon(PhosphorIconsFill.sparkle)),
      ]),
    );
  });

  testWidgets('ChummeAvatar: sizes, ring and frames', (tester) async {
    await _golden(
      tester,
      'avatars',
      height: 240,
      _column([
        _row(const [
          ChummeAvatar(name: 'Kim Jiwoo', size: ChummeAvatarSize.xs),
          ChummeAvatar(name: 'Kim Jiwoo', size: ChummeAvatarSize.sm),
          ChummeAvatar(name: 'Kim Jiwoo'),
          ChummeAvatar(name: 'Kim Jiwoo', size: ChummeAvatarSize.lg),
          ChummeAvatar(name: 'Kim Jiwoo', size: ChummeAvatarSize.lg, ring: true),
        ]),
        _row(const [
          ChummeAvatar(name: 'Mina', size: 80, frame: ChummeAvatarFrame.photocard),
          ChummeAvatar(
            name: 'Mina',
            size: 80,
            frame: ChummeAvatarFrame.photocard,
            biasColor: Colors.cyan,
          ),
        ]),
      ]),
    );
  });

  testWidgets('ChummeListCard: tappable, static, trailing, holo', (tester) async {
    await _golden(
      tester,
      'list_cards',
      height: 400,
      _column([
        ChummeListCard(
          title: 'My Recordings',
          subtitle: 'Every take you have saved',
          icon: const ChummeIconTile(icon: Icon(PhosphorIconsFill.microphone), size: 44),
          onPressed: () {},
        ),
        const ChummeListCard(title: 'Static row', subtitle: 'Not tappable'),
        ChummeListCard(
          title: 'Karaoke',
          trailing: const ChummeBadge(label: 'Live · 128', tone: ChummeBadgeTone.live),
          onPressed: () {},
        ),
        ChummeListCard(title: 'Holo', subtitle: 'Highlighted', holo: true, onPressed: () {}),
      ]),
    );
  });

  // Song titles, artists, usernames and room names come from people, so they
  // run long. Each one stops at an ellipsis; the badge and value beside it
  // keep their place.
  testWidgets('very long names', (tester) async {
    const long =
        'Supercalifragilisticexpialidocious (Extended Karaoke Remix) feat. Everyone We Know';
    await _golden(
      tester,
      'long_names',
      height: 320,
      _column([
        ChummeListCard(
          title: long,
          subtitle: 'by The Extraordinarily Long Named Collective of Midnight Singers',
          icon: const ChummeIconTile(icon: Icon(PhosphorIconsFill.microphone), size: 44),
          trailing: const ChummeBadge(label: 'Live · 128', tone: ChummeBadgeTone.live),
          onPressed: () {},
        ),
        ChummeListGroup(
          children: [
            ChummeListRow(
              title: '@the_user_with_the_longest_username_anyone_has_ever_picked',
              icon: PhosphorIconsRegular.user,
              value: 'Room: Late Night Ballads and Friends',
              onPressed: () {},
            ),
          ],
        ),
      ]),
    );
  });

  testWidgets('ChummeListGroup', (tester) async {
    await _golden(
      tester,
      'list_group',
      height: 280,
      ChummeListGroup(
        children: [
          ChummeListRow(
            title: 'Language',
            icon: PhosphorIconsRegular.globe,
            value: 'English',
            onPressed: () {},
          ),
          ChummeListRow(title: 'Notifications', icon: PhosphorIconsRegular.bell, onPressed: () {}),
          ChummeListRow(
            title: 'Log out',
            icon: PhosphorIconsRegular.signOut,
            accent: ChummePalette.coral400,
            onPressed: () {},
          ),
        ],
      ),
    );
  });

  testWidgets('ChummeFeatureCard: pair, footer, holo', (tester) async {
    await _golden(
      tester,
      'feature_cards',
      height: 300,
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: ChummeSpace.s3,
          children: [
            const Expanded(
              child: ChummeFeatureCard(
                icon: ChummeIconTile(icon: Icon(PhosphorIconsFill.musicNotes), size: 52),
                title: 'Music Playlist',
                subtitle: 'Browse songs',
              ),
            ),
            Expanded(
              child: ChummeFeatureCard(
                icon: const ChummeIconTile(icon: Icon(PhosphorIconsFill.microphone), size: 52),
                title: 'Karaoke',
                subtitle: 'Sing together',
                footer: const ChummeBadge(label: 'Live · 128', tone: ChummeBadgeTone.live),
                holo: true,
                onPressed: () {},
              ),
            ),
          ],
        ),
      ),
    );
  });

  testWidgets('ChummeGlassSurface: plain and holo', (tester) async {
    const content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [Text('Listening room'), Text('12 people')],
    );
    await _golden(
      tester,
      'glass_surfaces',
      height: 240,
      _column([
        const ChummeGlassSurface(padding: EdgeInsets.all(ChummeSpace.s4), child: content),
        ChummeGlassSurface(
          holo: true,
          padding: const EdgeInsets.all(ChummeSpace.s4),
          onPressed: () {},
          child: content,
        ),
      ]),
    );
  });

  testWidgets('ChummeNetworkBanner: offline and online', (tester) async {
    await _golden(
      tester,
      'network_banner',
      height: 160,
      _column(const [ChummeNetworkBanner(online: false), ChummeNetworkBanner(online: true)]),
    );
  });

  testWidgets('ChummeBottomNav', (tester) async {
    await _golden(
      tester,
      'bottom_nav',
      height: 160,
      const SizedBox.shrink(),
      bottomNav: ChummeBottomNav(items: _navItems, currentIndex: 2, onSelected: (_) {}),
    );
  });

  testWidgets('ChummeWaveform and ChummeSparkle', (tester) async {
    await _golden(
      tester,
      'waveform_sparkle',
      height: 140,
      _row(const [
        ChummeWaveform(),
        ChummeWaveform(active: false),
        ChummeSparkle(),
        ChummeSparkle(size: 32),
      ]),
    );
  });

  testWidgets('ChummeAmbientBackground', (tester) async {
    await _golden(
      tester,
      'ambient_background',
      height: 640,
      const SizedBox(width: _width, height: 640, child: ChummeAmbientBackground()),
    );
  });

  testWidgets('Large text (200%)', (tester) async {
    await _golden(
      tester,
      'large_text',
      height: 520,
      textScale: 2,
      _column([
        ChummeButton(label: 'Join the party', onPressed: () {}),
        const ChummeBadge(label: 'Live · 128', tone: ChummeBadgeTone.live),
        ChummeListCard(
          title: 'My Recordings',
          subtitle: 'Every take you have saved',
          icon: const ChummeIconTile(icon: Icon(PhosphorIconsFill.microphone), size: 44),
          onPressed: () {},
        ),
      ]),
    );
  });
}
