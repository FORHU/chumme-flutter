import 'dart:convert';
import 'dart:math' as math;

import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/community/data/room_category.dart';
import 'package:chumme/features/community/circles_view/circles_palette.dart';
import 'package:chumme/features/community/circles_view/circles_widgets.dart';
import 'package:chumme/features/community/circles_view/circles_globe_style.dart';
import 'package:chumme/features/community/circles_view/circles_top_bar.dart';
import 'package:chumme/features/community/globe/community_geo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// WCAG contrast ratio of two opaque colours.
double _contrast(Color a, Color b) {
  double lum(Color c) {
    double ch(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
  }

  final hi = math.max(lum(a), lum(b));
  final lo = math.min(lum(a), lum(b));
  return (hi + 0.05) / (lo + 0.05);
}

Widget _host(Brightness brightness, Widget child) => MaterialApp(
  theme: buildChummeTheme(brightness: brightness),
  home: Scaffold(body: Center(child: child)),
);

const _circle = RoomCategory(id: 'c1', name: 'BTS Army', membersCount: 1200, tags: ['K-pop']);
const _point = CommunityPoint(
  category: _circle,
  lng: 126.9,
  lat: 37.5,
  color: Color(0xFFC0406E),
  size: 10,
);

void main() {
  group('light palette', () {
    final d1 = CirclesColors.light;

    test('text holds 4.5:1 or better on the page and on cards', () {
      for (final ground in [d1.ground, d1.raised, d1.card]) {
        expect(_contrast(d1.text, ground), greaterThan(7));
        expect(_contrast(d1.textMuted, ground), greaterThan(4.5));
      }
      expect(_contrast(d1.hint, d1.field), greaterThan(4.5));
      expect(_contrast(d1.live, d1.raised), greaterThan(4.5));
      expect(_contrast(d1.onAccent, d1.accent), greaterThan(4.5));
      expect(_contrast(d1.onText, d1.text), greaterThan(4.5), reason: 'selected chip label');
    });

    test('rank and tag tones, deepened for text, hold 4.5:1 on a white card', () {
      for (final tone in [...CirclesColors.ranks, ...CirclesColors.tags]) {
        expect(_contrast(d1.ink(tone), d1.card), greaterThan(4.5), reason: '$tone');
      }
    });

    test('dark mode keeps the tones as they were', () {
      expect(CirclesColors.dark.ink(CirclesColors.ranks.first), CirclesColors.ranks.first);
    });
  });

  group('globe style', () {
    Map<String, dynamic> style(CirclesColors palette) =>
        jsonDecode(circlesGlobeStyleJson(palette: palette)) as Map<String, dynamic>;

    Object? paint(Map<String, dynamic> s, String layer, String key) =>
        ((s['layers'] as List).firstWhere((l) => l['id'] == layer) as Map)['paint'][key];

    Map<String, dynamic> basemap(Map<String, dynamic> s) =>
        ((s['imports'] as List).single as Map).cast<String, dynamic>();

    Map<String, dynamic> layer(Map<String, dynamic> s, String id) =>
        ((s['layers'] as List).cast<Map<String, dynamic>>().firstWhere((l) => l['id'] == id));

    test('light mode: the day basemap, a pale atmosphere, no stars', () {
      final s = style(CirclesColors.light);
      expect(basemap(s)['config'], {'theme': 'faded', 'lightPreset': 'day'});
      expect((s['fog'] as Map)['star-intensity'], 0);
      expect((s['fog'] as Map)['space-color'], 'rgba(251, 245, 247, 1.0)');
    });

    test('either mode: heat at every Circle, with clear ground, and solid dots', () {
      for (final palette in [CirclesColors.light, CirclesColors.dark]) {
        final s = style(palette);
        final layers = (s['layers'] as List).cast<Map<String, dynamic>>();
        expect(layers.where((l) => l['type'] == 'heatmap').map((l) => l['id']), [
          CirclesGlobeIds.heatLayer,
        ]);
        // Density 0 is clear, or the whole globe would take the first colour.
        final heatColor = paint(s, CirclesGlobeIds.heatLayer, 'heatmap-color') as List;
        expect(heatColor.sublist(0, 4), [
          'interpolate',
          ['linear'],
          ['heatmap-density'],
          0,
        ]);
        expect(heatColor[4], 'rgba(0, 0, 0, 0)');
        // Under the basemap's labels, so place names stay readable.
        expect(layer(s, CirclesGlobeIds.heatLayer)['slot'], 'middle');
        expect(layer(s, CirclesGlobeIds.dotLayer)['type'], 'symbol');
        expect(paint(s, CirclesGlobeIds.dotLayer, 'icon-emissive-strength'), 1);
        expect(layers.where((l) => l['id'] == 'd1-halo'), isEmpty, reason: 'no blurry glow');
      }
    });

    test('zoomed out, only the biggest tier glows or shows a dot; zoomed in, all do', () {
      final s = style(CirclesColors.dark);
      final dotSize = (layer(s, CirclesGlobeIds.dotLayer)['layout'] as Map)['icon-size'] as List;
      final heatWeight = paint(s, CirclesGlobeIds.heatLayer, 'heatmap-weight') as List;
      for (final expr in [dotSize, heatWeight]) {
        expect(expr.take(3).toList(), [
          'interpolate',
          ['linear'],
          ['zoom'],
        ]);
        // The first stop lets in tier 0 only.
        expect((expr[4] as List).take(2).toList(), [
          'case',
          [
            '<=',
            ['get', 'tier'],
            0,
          ],
        ]);
        // The last stop has no tier gate.
        expect(expr.last, isNot(isA<List<Object?>>().having((l) => l.first, 'op', 'case')));
      }
      expect(dotSize.last, contains(equals(['get', 'localWeight'])));
    });

    test('tiers by rank: the busiest Circle is tier 0, the quietest the last', () {
      CommunityPoint pointWith(String id, int members) => CommunityPoint(
        category: RoomCategory(id: id, name: id, membersCount: members),
        lng: 0,
        lat: 0,
        color: const Color(0xFFC0406E),
        size: 10,
      );
      final points = [for (var i = 0; i < 10; i++) pointWith('c$i', (10 - i) * 10)];
      final json = jsonDecode(
        circlesPointsGeoJson(points, (_) => const Color(0xFFC0406E)),
      ) as Map<String, dynamic>;
      final tiers = <String, int>{
        for (final f in (json['features'] as List).cast<Map<String, dynamic>>())
          (f['properties'] as Map<String, dynamic>)['id'] as String:
              (f['properties'] as Map<String, dynamic>)['tier'] as int,
      };
      expect(tiers['c0'], 0);
      expect(tiers['c9'], 3);
      // Never fewer tiers as members fall.
      for (var i = 1; i < 10; i++) {
        expect(tiers['c$i'], greaterThanOrEqualTo(tiers['c${i - 1}'] as int));
      }
    });

    test('dark mode: the night basemap and globe, as before', () {
      final s = style(CirclesColors.dark);
      expect(basemap(s)['config'], {'theme': 'faded', 'lightPreset': 'night'});
      expect((s['fog'] as Map)['star-intensity'], 0.1);
      expect(paint(s, 'd1-graticule', 'line-color'), 'rgba(255, 255, 255, 0.07)');
    });
  });

  group('widgets', () {
    Color? colorOf(WidgetTester tester, String text) =>
        tester.widget<Text>(find.text(text)).style?.color;

    testWidgets('circle card: ink text on a white card in light, white in dark', (tester) async {
      Widget card() => GlobeCircleCard(
        point: _point,
        color: _point.color,
        selected: false,
        onTap: () {},
        onJoin: () {},
        onLongPress: () {},
      );

      await tester.pumpWidget(_host(Brightness.light, card()));
      expect(colorOf(tester, 'BTS Army'), CirclesColors.light.text);
      expect(colorOf(tester, '1.2k members · South Korea'), CirclesColors.light.textMuted);
      expect(
        tester
            .widget<Material>(
              find
                  .descendant(of: find.byType(GlobeCircleCard), matching: find.byType(Material))
                  .first,
            )
            .color,
        CirclesColors.light.raised,
      );

      await tester.pumpWidget(_host(Brightness.dark, card()));
      await tester.pumpAndSettle(); // the theme eases between modes
      expect(colorOf(tester, 'BTS Army'), CirclesColors.dark.text);
    });

    testWidgets('tag chips: the picked one is ink with a white label; idle ones are outlined', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          Brightness.light,
          CircleTagChips(tags: const ['K-pop'], selected: null, onSelect: (_) {}),
        ),
      );
      final d1 = CirclesColors.light;
      expect(colorOf(tester, 'All'), d1.onText);
      expect(colorOf(tester, 'K-pop'), d1.text);

      Material chip(String label) => tester.widget<Material>(
        find.ancestor(of: find.text(label), matching: find.byType(Material)).first,
      );
      expect(chip('All').color, d1.text);
      expect(chip('K-pop').color, d1.raised);
      expect((chip('K-pop').shape as RoundedRectangleBorder).side.color, d1.chipEdge);
    });

    testWidgets('header and search pill read on a light page', (tester) async {
      await tester.pumpWidget(
        _host(
          Brightness.light,
          CirclesTopBar(points: const [_point], onCreate: () {}, onSearch: () {}),
        ),
      );
      final d1 = CirclesColors.light;
      expect(colorOf(tester, 'Circles'), d1.text);
      expect(colorOf(tester, 'Search circles, fandoms or places'), d1.hint);
      final pill = tester.widget<Material>(
        find
            .ancestor(
              of: find.text('Search circles, fandoms or places'),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(pill.color, d1.field);
    });

    testWidgets('top bar: folded, the search pill becomes an icon beside create', (tester) async {
      Widget bar({required bool compact}) => _host(
        Brightness.light,
        CirclesTopBar(points: const [_point], onCreate: () {}, onSearch: () {}, compact: compact),
      );
      const label = 'Search circles, fandoms or places';
      final search = find.bySemanticsLabel('Search circles');
      final create = find.byTooltip('Start a circle');

      await tester.pumpWidget(bar(compact: false));
      expect(find.text(label), findsOneWidget);
      final pillSize = tester.getSize(search);
      expect(pillSize.width, greaterThan(200));

      await tester.pumpWidget(bar(compact: true));
      await tester.pumpAndSettle();
      expect(find.text(label), findsNothing);
      expect(tester.getSize(search), const Size(44, 44));
      expect(tester.getSize(create), const Size(44, 44));
      // Beside create, on the same row, left of it.
      expect(tester.getCenter(search).dy, tester.getCenter(create).dy);
      expect(tester.getTopRight(search).dx, lessThan(tester.getTopLeft(create).dx));

      await tester.pumpWidget(bar(compact: false));
      await tester.pumpAndSettle();
      expect(find.text(label), findsOneWidget);
      expect(tester.getSize(search), pillSize);
    });
  });
}
