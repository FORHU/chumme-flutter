import 'dart:io';

import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/ds/dialogs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> open(WidgetTester tester, Future<void> Function(BuildContext) show) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildChummeTheme(),
        home: Builder(
          builder: (context) =>
              TextButton(onPressed: () => show(context), child: const Text('open')),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('dialogs take the theme’s surface and corners', (tester) async {
    await open(tester, (c) => showChummeNotice(c, title: 'Saved', message: 'All done.'));
    final theme = Theme.of(tester.element(find.text('Saved')));
    final material = tester.widget<Material>(
      find.descendant(of: find.byType(Dialog), matching: find.byType(Material)).first,
    );
    expect(material.color, theme.dialogTheme.backgroundColor);
    expect(material.shape, theme.dialogTheme.shape);
    expect(material.shape, isA<RoundedRectangleBorder>());
  });

  testWidgets('a notice that isn’t dismissible stays until its button', (tester) async {
    await open(
      tester,
      (c) => showChummeNotice(
        c,
        title: 'Invalid Room Key',
        message: 'Check the code.',
        actionLabel: 'Go Back',
        icon: const Icon(Icons.lock, key: Key('icon')),
        dismissible: false,
      ),
    );
    expect(find.byKey(const Key('icon')), findsOneWidget);

    await tester.tapAt(const Offset(5, 5)); // the barrier
    await tester.pumpAndSettle();
    expect(find.text('Invalid Room Key'), findsOneWidget);

    await tester.tap(find.text('Go Back'));
    await tester.pumpAndSettle();
    expect(find.text('Invalid Room Key'), findsNothing);
  });

  testWidgets('showChummeDialog caps its content and returns what it pops', (tester) async {
    String? picked;
    await open(tester, (c) async {
      picked = await showChummeDialog<String>(
        c,
        maxWidth: 300,
        maxHeightFactor: 0.5,
        builder: (context) => SingleChildScrollView(
          child: Column(
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context, 'en'),
                child: const Text('English'),
              ),
              const SizedBox(height: 2000),
            ],
          ),
        ),
      );
    });
    // The card, not the Dialog: that spans the screen, margins and all.
    final size = tester.getSize(
      find.descendant(of: find.byType(Dialog), matching: find.byType(Material)).first,
    );
    expect(size.width, lessThanOrEqualTo(300));
    expect(size.height, lessThanOrEqualTo(600 * 0.5));

    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(picked, 'en');
  });

  test('every dialog opens through lib/ds/dialogs.dart', () {
    final direct = [
      for (final file in Directory('lib').listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart') &&
            !file.path.replaceAll(r'\', '/').endsWith('lib/ds/dialogs.dart') &&
            RegExp(r'\bshowDialog\b|\bAlertDialog\(|\bDialog\(').hasMatch(file.readAsStringSync()))
          file.path,
    ];
    expect(direct, isEmpty, reason: 'use showChummeConfirm / showChummeNotice / showChummeDialog');
  });
}
