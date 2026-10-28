import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/collab/widgets/library_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pump(WidgetTester tester, Brightness brightness) => tester.pumpWidget(
    MaterialApp(
      theme: buildChummeTheme(brightness: brightness),
      home: Scaffold(
        body: LibraryTabBar<String>(
          tabs: const [('all', 'All'), ('songs', 'Songs')],
          selected: 'all',
          onSelected: (_) {},
        ),
      ),
    ),
  );

  /// The pill behind a label, and the label's colour.
  (Material, Color?) chip(WidgetTester tester, String label) {
    final pill = tester.widget<Material>(
      find.ancestor(of: find.text(label), matching: find.byType(Material)).first,
    );
    return (pill, tester.widget<Text>(find.text(label)).style?.color);
  }

  testWidgets('light mode: idle chips are white outlined pills with readable ink', (tester) async {
    await pump(tester, Brightness.light);
    final c = ChummeTheme.light.colors;

    final (idle, idleLabel) = chip(tester, 'Songs');
    expect(idle.color, c.surfaceCard);
    expect((idle.shape as StadiumBorder).side.color, c.borderStrong);
    expect(idleLabel, c.textPrimary);

    final (active, activeLabel) = chip(tester, 'All');
    expect(active.color, c.brandPrimary);
    expect(activeLabel, c.textOnBrand, reason: 'white on the brand fill, not ink');
  });

  testWidgets('dark mode: unchanged grey pills with white labels', (tester) async {
    await pump(tester, Brightness.dark);
    final c = ChummeTheme.dark.colors;

    final (idle, idleLabel) = chip(tester, 'Songs');
    expect(idle.color, isNot(c.surfaceCard));
    expect(idleLabel, c.textPrimary);
    expect(chip(tester, 'All').$2, c.textOnBrand);
  });
}
