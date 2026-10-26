import 'package:chumme/app/keyboard_dismiss.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final field = FocusNode();
  var pressed = 0;

  Future<void> pump(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => TapOutsideClosesKeyboard(child: child!),
      home: Scaffold(
        body: Column(
          children: [
            TextField(focusNode: field),
            TextButton(onPressed: () => pressed++, child: const Text('Send')),
            const Expanded(child: SizedBox.expand()),
          ],
        ),
      ),
    ),
  );

  testWidgets('a tap on empty space closes the keyboard', (tester) async {
    await pump(tester);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(field.hasFocus, isTrue);

    await tester.tapAt(const Offset(200, 500));
    await tester.pump();
    expect(field.hasFocus, isFalse);
  });

  testWidgets('buttons and the field still get their taps', (tester) async {
    await pump(tester);
    await tester.tap(find.byType(TextField));
    await tester.pump();

    await tester.tap(find.text('Send'));
    await tester.pump();
    expect(pressed, 1);
    expect(field.hasFocus, isTrue, reason: 'a button press is not a tap outside');
  });
}
