import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/dev/large_text_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('renders at every scale and width without layout errors', (tester) async {
    // Phone width, tall enough that the lazy list builds every section.
    tester.view.physicalSize = const Size(390, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(theme: buildChummeTheme(), home: const LargeTextScreen()));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(find.text('ChummeNetworkBanner'), findsOneWidget);

    for (final narrow in [true, false]) {
      for (final (label, _) in LargeTextScreen.scales) {
        await tester.tap(find.widgetWithText(ChoiceChip, label));
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull, reason: '$label, narrow: $narrow');
      }
      await tester.tap(find.byType(FilterChip));
      await tester.pump(const Duration(milliseconds: 300));
    }

    // Unmount so the badge loop stops before the test ends.
    await tester.pumpWidget(const SizedBox());
  });
}
