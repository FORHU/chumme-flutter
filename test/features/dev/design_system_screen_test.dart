import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/dev/design_system_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('renders every section at phone width without layout errors', (tester) async {
    // Phone width, tall enough that the lazy list builds every section.
    tester.view.physicalSize = const Size(390, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(theme: buildChummeTheme(), home: const DesignSystemScreen()),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(find.text('ChummeWaveform'), findsOneWidget);

    // Every toggle on and off again.
    for (final chip in [
      'Loading',
      'Disabled',
      'Live',
      'Holo',
      'Ring',
      'Playing',
      'Drift',
      'Reduce motion',
    ]) {
      await tester.tap(find.widgetWithText(FilterChip, chip));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull, reason: chip);
    }

    // Unmount so the badge timer and loops stop before the test ends.
    await tester.pumpWidget(const SizedBox());
  });
}
