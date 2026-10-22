import 'dart:async';

import 'package:chumme/app/network_banner.dart';
import 'package:chumme/core/network/connectivity.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/ds/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _offline = 'No internet connection';
const _backOnline = 'Back online';

/// Stands in for the app's screens: shows the status bar height it's given
/// and counts how often it's created, to catch the navigator being rebuilt.
class _Screen extends StatefulWidget {
  const _Screen();

  static var created = 0;

  @override
  State<_Screen> createState() => _ScreenState();
}

class _ScreenState extends State<_Screen> {
  @override
  void initState() {
    super.initState();
    _Screen.created++;
  }

  @override
  Widget build(BuildContext context) =>
      Scaffold(body: Text('top ${MediaQuery.paddingOf(context).top}'));
}

void main() {
  late StreamController<bool> network;

  setUp(() {
    network = StreamController<bool>();
    _Screen.created = 0;
  });
  tearDown(() => network.close());

  Future<void> pumpApp(WidgetTester tester) async {
    // A 24dp status bar.
    tester.view.padding = const FakeViewPadding(top: 72);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [isOnlineProvider.overrideWith((ref) => network.stream)],
        child: MaterialApp(
          theme: buildChummeTheme(),
          builder: (context, child) => NetworkBanner(child: child!),
          home: const _Screen(),
        ),
      ),
    );
  }

  Future<void> goOffline(WidgetTester tester) async {
    network.add(false);
    await tester.pump();
    await tester.pump(NetworkBanner.offlineDelay);
    await tester.pumpAndSettle();
  }

  testWidgets('stays hidden while loading and while online', (tester) async {
    await pumpApp(tester);
    expect(find.text(_offline), findsNothing);
    expect(find.text('top 24.0'), findsOneWidget);

    network.add(true);
    await tester.pumpAndSettle();
    expect(find.text(_offline), findsNothing);
    expect(find.text(_backOnline), findsNothing);
  });

  testWidgets('a short drop never shows', (tester) async {
    await pumpApp(tester);
    network.add(true);
    await tester.pump();

    network.add(false);
    await tester.pump();
    await tester.pump(NetworkBanner.offlineDelay - const Duration(milliseconds: 100));
    network.add(true);
    await tester.pump();
    await tester.pump(NetworkBanner.offlineDelay);
    await tester.pumpAndSettle();

    expect(find.text(_offline), findsNothing);
    expect(find.text(_backOnline), findsNothing);
  });

  testWidgets('shows once offline long enough and takes the status bar', (tester) async {
    await pumpApp(tester);
    await goOffline(tester);

    expect(find.text(_offline), findsOneWidget);
    // The banner sits behind the status bar, so the screen gets none.
    expect(find.text('top 0.0'), findsOneWidget);
    // And pushes the screen down rather than covering it.
    final bannerBottom = tester.getBottomLeft(find.byType(ChummeNetworkBanner)).dy;
    expect(bannerBottom, greaterThan(24));
    expect(tester.getTopLeft(find.byType(Scaffold)).dy, bannerBottom);
  });

  testWidgets('says back online when the network returns, then goes', (tester) async {
    await pumpApp(tester);
    await goOffline(tester);

    network.add(true);
    await tester.pump();
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(find.text(_backOnline), findsOneWidget);
    expect(find.text(_offline), findsNothing);

    await tester.pump(NetworkBanner.backOnlineFor);
    await tester.pumpAndSettle();
    expect(find.text(_backOnline), findsNothing);
    expect(find.text('top 24.0'), findsOneWidget);
  });

  testWidgets('dropping again while back online shows offline at once', (tester) async {
    await pumpApp(tester);
    await goOffline(tester);
    network.add(true);
    await tester.pumpAndSettle();
    expect(find.text(_backOnline), findsOneWidget);

    network.add(false);
    await tester.pumpAndSettle();
    expect(find.text(_offline), findsOneWidget);

    // The back-online timer was dropped with it.
    await tester.pump(NetworkBanner.backOnlineFor * 2);
    await tester.pumpAndSettle();
    expect(find.text(_offline), findsOneWidget);
  });

  testWidgets('dropping again while sliding away brings it back', (tester) async {
    await pumpApp(tester);
    await goOffline(tester);
    network.add(true);
    await tester.pumpAndSettle();
    await tester.pump(NetworkBanner.backOnlineFor);
    await tester.pump(NetworkBanner.slide ~/ 2);

    network.add(false);
    await tester.pumpAndSettle();
    expect(find.text(_offline), findsOneWidget);
    expect(find.text('top 0.0'), findsOneWidget);
  });

  testWidgets('the screens underneath keep their state', (tester) async {
    await pumpApp(tester);
    await goOffline(tester);
    network.add(true);
    await tester.pumpAndSettle();
    await tester.pump(NetworkBanner.backOnlineFor);
    await tester.pumpAndSettle();

    expect(_Screen.created, 1);
  });
}
