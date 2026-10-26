import 'dart:io';

import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/ds/sheets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// A phone with a home indicator (34) and, when [keyboard], a keyboard up.
  Future<void> openSheet(
    WidgetTester tester, {
    double keyboard = 0,
    double? maxHeightFactor,
    Widget content = const SizedBox(key: Key('content'), height: 120),
  }) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1
      ..padding = const FakeViewPadding(top: 47, bottom: 34)
      ..viewInsets = FakeViewPadding(bottom: keyboard);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildChummeTheme(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showChummeSheet<void>(
              context,
              maxHeightFactor: maxHeightFactor,
              builder: (_) => content,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('has the drag handle and the theme’s shape', (tester) async {
    await openSheet(tester);
    final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
    expect(sheet.showDragHandle, isTrue);
    expect(find.bySemanticsLabel(RegExp('Dismiss')), findsWidgets);
    final shape = Theme.of(tester.element(find.byKey(const Key('content')))).bottomSheetTheme.shape;
    expect(shape, isA<RoundedRectangleBorder>());
  });

  testWidgets('content sits clear of the home indicator', (tester) async {
    await openSheet(tester);
    final bottom = tester.getBottomLeft(find.byKey(const Key('content'))).dy;
    expect(bottom, 844 - 34);
  });

  testWidgets('content rides above the keyboard, padded once', (tester) async {
    await openSheet(tester, keyboard: 300);
    final bottom = tester.getBottomLeft(find.byKey(const Key('content'))).dy;
    // The keyboard covers the home indicator, so only its height counts,
    // even though this view still reports the indicator too.
    expect(bottom, 844 - 300);
    final inner = MediaQuery.of(tester.element(find.byKey(const Key('content'))));
    expect(inner.viewInsets.bottom, 0, reason: 'nothing inside pads for it again');
    expect(inner.padding.bottom, 0);
  });

  testWidgets('maxHeightFactor caps a tall sheet; without it, it stops under the status bar', (
    tester,
  ) async {
    const tall = SizedBox(key: Key('content'), height: 2000);
    await openSheet(
      tester,
      maxHeightFactor: 0.5,
      content: const SingleChildScrollView(child: tall),
    );
    expect(tester.getSize(find.byType(BottomSheet)).height, 844 * 0.5);

    Navigator.of(tester.element(find.byKey(const Key('content')))).pop();
    await tester.pumpAndSettle();
    await openSheet(tester, content: const SingleChildScrollView(child: tall));
    expect(tester.getTopLeft(find.byType(BottomSheet)).dy, 47);
  });

  test('every bottom sheet opens through showChummeSheet', () {
    final direct = [
      for (final file in Directory('lib').listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart') &&
            !file.path.replaceAll(r'\', '/').endsWith('lib/ds/sheets.dart') &&
            file.readAsStringSync().contains('showModalBottomSheet'))
          file.path,
    ];
    expect(direct, isEmpty, reason: 'use showChummeSheet from lib/ds/sheets.dart');
  });
}
