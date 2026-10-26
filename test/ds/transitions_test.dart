import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/collab/widgets/artwork.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every platform pushes screens the same way: a slide from the right', () {
    final builders = buildChummeTheme().pageTransitionsTheme.builders;
    for (final platform in TargetPlatform.values) {
      expect(builders[platform], isA<CupertinoPageTransitionsBuilder>(), reason: '$platform');
    }
  });

  testWidgets('the playing cover flies from the mini player into the full player', (tester) async {
    Widget cover(double size) => Hero(
      tag: nowPlayingArtworkTag,
      child: SizedBox.square(dimension: size),
    );
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        theme: buildChummeTheme(),
        home: Scaffold(
          body: Align(alignment: Alignment.bottomLeft, child: cover(40)),
        ),
      ),
    );

    nav.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(body: Center(child: cover(300))),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    // Mid-flight: one cover, on the overlay, between the two sizes.
    final size = tester.getSize(find.byType(SizedBox).last).width;
    expect(size, inExclusiveRange(40, 300));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(SizedBox).last).width, 300);
  });
}
