import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/ds/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

// Android's largest font setting is 200%. A RenderFlex overflow is reported as
// a test failure, so pumping one frame is the check. (No pumpAndSettle: the
// live badge dot loops.) The test font draws every glyph a full em wide, so
// this is stricter than a real font.
const _scale = 2.0;

// A small phone, where large text runs out of room first.
const _phone = Size(320, 640);

Future<void> _pumpLarge(WidgetTester tester, Widget child, {bool bottomNav = false}) async {
  tester.view
    ..physicalSize = _phone
    ..devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = _scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  await tester.pumpWidget(
    MaterialApp(
      theme: buildChummeTheme(),
      home: Scaffold(
        body: bottomNav ? null : Center(child: child),
        bottomNavigationBar: bottomNav ? child : null,
      ),
    ),
  );
  expect(MediaQuery.textScalerOf(tester.element(find.byType(Scaffold))).scale(10), 10 * _scale);
}

void main() {
  testWidgets('ChummeButton', (tester) async {
    await _pumpLarge(
      tester,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final size in ChummeButtonSize.values)
            ChummeButton(label: 'Join the listening party', size: size, onPressed: () {}),
        ],
      ),
    );
  });

  testWidgets('ChummeBadge', (tester) async {
    await _pumpLarge(
      tester,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final tone in ChummeBadgeTone.values)
            ChummeBadge(label: 'Bias: Kim Jiwoo', tone: tone, biasColor: Colors.cyan),
        ],
      ),
    );
  });

  testWidgets('ChummeListCard', (tester) async {
    await _pumpLarge(
      tester,
      ChummeListCard(
        title: 'My Recordings',
        subtitle: 'Every take you have saved',
        icon: const Icon(Icons.mic),
        onPressed: () {},
      ),
    );
  });

  testWidgets('ChummeFeatureCard', (tester) async {
    await _pumpLarge(
      tester,
      ChummeFeatureCard(
        title: 'Karaoke',
        subtitle: 'Sing together',
        icon: const Icon(Icons.mic),
        footer: const ChummeBadge(label: 'Live · 128'),
        onPressed: () {},
      ),
    );
  });

  testWidgets('ChummeListGroup with a value', (tester) async {
    await _pumpLarge(
      tester,
      ChummeListGroup(
        children: [
          ChummeListRow(
            title: 'Language',
            icon: Icons.language,
            value: '12',
            onPressed: () {},
          ),
          ChummeListRow(title: 'Notifications', icon: Icons.notifications, onPressed: () {}),
        ],
      ),
    );
    // A short value keeps its own width: the title gets the rest and the
    // chevron stays at the edge, in line with the row without a value.
    final chevrons = find.byIcon(PhosphorIconsRegular.caretRight);
    expect(tester.getTopRight(chevrons.at(0)).dx, tester.getTopRight(chevrons.at(1)).dx);
  });

  testWidgets('ChummeNetworkBanner', (tester) async {
    await _pumpLarge(tester, const ChummeNetworkBanner(online: false));
  });

  testWidgets('ChummeBottomNav', (tester) async {
    await _pumpLarge(
      tester,
      bottomNav: true,
      ChummeBottomNav(
        currentIndex: 0,
        onSelected: (_) {},
        items: const [
          ChummeBottomNavItem(
            icon: Icons.public_outlined,
            selectedIcon: Icons.public,
            label: 'Circles',
          ),
          ChummeBottomNavItem(
            icon: Icons.sports_soccer_outlined,
            selectedIcon: Icons.sports_soccer,
            label: 'Sports',
          ),
          ChummeBottomNavItem(icon: Icons.mic_none, selectedIcon: Icons.mic, label: 'Collab'),
          ChummeBottomNavItem(
            icon: Icons.person_outline,
            selectedIcon: Icons.person,
            label: 'Profile',
          ),
        ],
      ),
    );
  });
}
