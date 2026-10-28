import 'package:chumme/ds/tokens.dart';
import 'package:chumme/ds/widgets/chumme_list_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _list(List<String> ids, {bool reduceMotion = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: ChummeListMotion(
      ids: ids,
      child: ListView(
        children: [
          for (final id in ids)
            ChummeAppear(
              key: ValueKey(id),
              id: id,
              child: Builder(
                builder: (row) => SizedBox(
                  height: 50,
                  child: TextButton(
                    onPressed: () => ChummeAppear.leave(row),
                    child: Text('Row $id'),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  ),
);

double _height(WidgetTester tester, String id) =>
    tester.getSize(find.byKey(ValueKey(id), skipOffstage: false)).height;

void main() {
  testWidgets('rows there from the start hold still', (tester) async {
    await tester.pumpWidget(_list(['a', 'b']));
    expect(_height(tester, 'a'), 50);
    expect(_height(tester, 'b'), 50);
  });

  testWidgets('a new row grows in; the others don’t move', (tester) async {
    await tester.pumpWidget(_list(['a', 'b']));
    await tester.pumpWidget(_list(['a', 'c', 'b']));
    await tester.pump(const Duration(milliseconds: 50));
    expect(_height(tester, 'c'), inExclusiveRange(0, 50));
    expect(_height(tester, 'a'), 50);
    expect(_height(tester, 'b'), 50);

    await tester.pump(ChummeMotion.state);
    expect(_height(tester, 'c'), 50);
  });

  testWidgets('leave plays a row out before it’s removed', (tester) async {
    await tester.pumpWidget(_list(['a', 'b']));
    await tester.tap(find.text('Row a'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(_height(tester, 'a'), inExclusiveRange(0, 50));
    await tester.pumpAndSettle();
    expect(_height(tester, 'a'), 0);
  });

  testWidgets('with reduced motion, a new row is simply there', (tester) async {
    await tester.pumpWidget(_list(['a'], reduceMotion: true));
    await tester.pumpWidget(_list(['a', 'b'], reduceMotion: true));
    await tester.pump();
    expect(_height(tester, 'b'), 50);
  });
}
