import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/ds/tokens.dart';
import 'package:chumme/ds/widgets/chumme_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child) => MaterialApp(
  theme: buildChummeTheme(),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('calls onPressed on tap', (tester) async {
    var taps = 0;
    await tester.pumpWidget(_host(ChummeButton(label: 'Go', onPressed: () => taps++)));
    await tester.tap(find.byType(ChummeButton));
    await tester.pumpAndSettle();
    expect(taps, 1);
  });

  testWidgets('disabled: no tap, dimmed, announced as disabled', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_host(const ChummeButton(label: 'Go', onPressed: null)));
    await tester.tap(find.byType(ChummeButton), warnIfMissed: false);

    final opacity = tester.widget<AnimatedOpacity>(
      find.descendant(of: find.byType(ChummeButton), matching: find.byType(AnimatedOpacity)),
    );
    expect(opacity.opacity, ChummeOpacity.disabled);
    expect(
      tester.getSemantics(find.byType(ChummeButton)),
      isSemantics(label: 'Go', isButton: true, hasEnabledState: true, isEnabled: false),
    );
    semantics.dispose();
  });

  testWidgets('loading: spinner, no tap, not dimmed, announced as loading', (tester) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(
      _host(ChummeButton(label: 'Go', loading: true, onPressed: () => taps++)),
    );
    await tester.tap(find.byType(ChummeButton), warnIfMissed: false);
    await tester.pump(ChummeMotion.state);

    expect(taps, 0);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    final opacity = tester.widget<AnimatedOpacity>(
      find.descendant(of: find.byType(ChummeButton), matching: find.byType(AnimatedOpacity)),
    );
    expect(opacity.opacity, 1);
    expect(
      tester.getSemantics(find.byType(ChummeButton)),
      isSemantics(label: 'Go', value: 'Loading', isEnabled: false),
    );
    semantics.dispose();
  });

  testWidgets('spinner leaves the tree once loading ends', (tester) async {
    await tester.pumpWidget(_host(ChummeButton(label: 'Go', loading: true, onPressed: () {})));
    await tester.pumpWidget(_host(ChummeButton(label: 'Go', onPressed: () {})));
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('every variant and size lays out side by side in a Row', (tester) async {
    await tester.pumpWidget(
      _host(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final size in ChummeButtonSize.values)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final variant in ChummeButtonVariant.values)
                    ChummeButton(label: 'Go', variant: variant, size: size, onPressed: () {}),
                ],
              ),
          ],
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    // sm is 36 tall but padded to Material's 48dp tap target.
    expect(tester.getSize(find.byType(ChummeButton).first).height, kMinInteractiveDimension);
  });
}
