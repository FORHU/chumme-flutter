import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/ds/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _items = [
  ChummeBottomNavItem(icon: Icons.public_outlined, selectedIcon: Icons.public, label: 'Circles'),
  ChummeBottomNavItem(
    icon: Icons.sports_soccer_outlined,
    selectedIcon: Icons.sports_soccer,
    label: 'Sports',
  ),
  ChummeBottomNavItem(icon: Icons.mic_none, selectedIcon: Icons.mic, label: 'Collab'),
  ChummeBottomNavItem(icon: Icons.person_outline, selectedIcon: Icons.person, label: 'Profile'),
];

Widget _host({int index = 0, ValueChanged<int>? onSelected, double keyboard = 0}) => MaterialApp(
  theme: buildChummeTheme(),
  home: MediaQuery(
    data: MediaQueryData(viewInsets: EdgeInsets.only(bottom: keyboard)),
    child: Scaffold(
      bottomNavigationBar: ChummeBottomNav(
        items: _items,
        currentIndex: index,
        onSelected: onSelected ?? (_) {},
      ),
    ),
  ),
);

void main() {
  testWidgets('shows the selected tab filled in the brand colour, the rest outlined', (
    tester,
  ) async {
    await tester.pumpWidget(_host(index: 1));

    expect(find.byIcon(Icons.sports_soccer), findsOneWidget);
    expect(find.byIcon(Icons.sports_soccer_outlined), findsNothing);
    expect(find.byIcon(Icons.public_outlined), findsOneWidget);

    final brand = buildChummeTheme().extension<ChummeTheme>()!.colors.brandPrimary;
    expect(tester.widget<Icon>(find.byIcon(Icons.sports_soccer)).color, brand);
    expect(tester.widget<Icon>(find.byIcon(Icons.public_outlined)).color, isNot(brand));
  });

  testWidgets('reports the tapped index, including the current tab', (tester) async {
    final taps = <int>[];
    await tester.pumpWidget(_host(index: 0, onSelected: taps.add));

    await tester.tap(find.text('Collab'));
    await tester.tap(find.text('Circles'));
    await tester.pumpAndSettle();

    expect(taps, [2, 0]);
  });

  testWidgets('labels each tab as a button and marks the selected one', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_host(index: 3));

    expect(
      tester.getSemantics(find.bySemanticsLabel('Profile')),
      isSemantics(label: 'Profile', isButton: true, isSelected: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Circles')),
      isSemantics(label: 'Circles', isButton: true, isSelected: false, hasTapAction: true),
    );
    semantics.dispose();
  });

  testWidgets('hides while the keyboard is open', (tester) async {
    await tester.pumpWidget(_host(keyboard: 300));
    expect(find.text('Circles'), findsNothing);
  });

  testWidgets('light mode: solid card bar, idle tabs at full-strength muted text', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildChummeTheme(brightness: Brightness.light),
        home: Scaffold(
          bottomNavigationBar: ChummeBottomNav(items: _items, currentIndex: 3, onSelected: (_) {}),
        ),
      ),
    );
    final c = ChummeTheme.light.colors;

    final bar =
        tester
                .widget<DecoratedBox>(
                  find
                      .descendant(
                        of: find.byType(ChummeBottomNav),
                        matching: find.byType(DecoratedBox),
                      )
                      .first,
                )
                .decoration
            as BoxDecoration;
    expect(bar.gradient, isNull);
    expect(bar.color, c.surfaceCard);

    expect(tester.widget<Icon>(find.byIcon(Icons.public_outlined)).color, c.textMuted);
    expect(tester.widget<Icon>(find.byIcon(Icons.person)).color, c.brandPrimary);
    final idle = find.ancestor(of: find.text('Circles'), matching: find.byType(AnimatedOpacity));
    expect(tester.widget<AnimatedOpacity>(idle.first).opacity, 1);
  });

  testWidgets('selected icon springs to 1.06 and settles', (tester) async {
    await tester.pumpWidget(_host(index: 0));
    await tester.pumpWidget(_host(index: 1));
    await tester.pumpAndSettle();

    final scale = tester.widget<Transform>(
      find.ancestor(of: find.byIcon(Icons.sports_soccer), matching: find.byType(Transform)).first,
    );
    expect(scale.transform.getMaxScaleOnAxis(), closeTo(1.06, 0.001));
  });
}
