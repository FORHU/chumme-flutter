import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/ds/toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pumps a screen and hands back a context under its Scaffold.
Future<BuildContext> _host(WidgetTester tester) async {
  late BuildContext context;
  await tester.pumpWidget(
    MaterialApp(
      theme: buildChummeTheme(),
      home: Scaffold(
        body: Builder(
          builder: (c) {
            context = c;
            return const SizedBox.expand();
          },
        ),
      ),
    ),
  );
  return context;
}

void main() {
  testWidgets('a new toast replaces the one showing', (tester) async {
    final context = await _host(tester);
    showChummeToast(context, 'First');
    await tester.pumpAndSettle();
    showChummeToast(context, 'Second');
    await tester.pumpAndSettle();

    expect(find.text('First'), findsNothing);
    expect(find.text('Second'), findsOneWidget);
  });

  testWidgets('a title reads as a bold first line', (tester) async {
    final context = await _host(tester);
    showChummeToast(context, 'The host left.', title: 'Studio Closed');
    await tester.pumpAndSettle();

    final text = tester.widget<Text>(find.byType(Text).last);
    final title = (text.textSpan! as TextSpan).children!.first as TextSpan;
    expect(text.textSpan!.toPlainText(), 'Studio Closed\nThe host left.');
    expect(title.style?.fontWeight, FontWeight.w700);
  });

  testWidgets('without a messenger it does nothing', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      Builder(
        builder: (c) {
          context = c;
          return const SizedBox();
        },
      ),
    );
    showChummeToast(context, 'Nobody hears this');
    await tester.pump();
    expect(find.byType(SnackBar), findsNothing);
  });
}
