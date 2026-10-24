import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import 'globe_style.dart';
import 'hud_text.dart';

/// Width of the bottom-left legend (RN `LEGEND_W`); the corner panel keeps
/// clear of it.
const double heatLegendW = 132;

BoxDecoration _legendShell() => BoxDecoration(
  color: ChummeColors.glassSurfaceStrong,
  borderRadius: BorderRadius.circular(ChummeRadius.lg),
  border: Border.all(color: ChummeColors.hairlineLight),
);

/// What the heat colours mean, while the heat is what's on screen (RN
/// `HeatLegend`). Its gradient comes from [heatStops], the map's own ramp.
class HeatLegend extends StatelessWidget {
  const HeatLegend({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label:
        'Heatmap legend. Colour shows how many members are nearby, '
        'from few in cyan to many in red.',
    excludeSemantics: true,
    child: Container(
      width: heatLegendW,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: _legendShell(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 5,
        children: [
          Text('Members nearby', style: HudText.regular(11, ChummeColors.textSecondary)),
          Container(
            height: 6,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              gradient: LinearGradient(
                // The transparent first stop has nothing to show.
                colors: [for (final (_, c) in heatStops.skip(1)) c.withValues(alpha: 1)],
                stops: [for (final (d, _) in heatStops.skip(1)) d],
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Few', style: HudText.regular(10, ChummeColors.textMuted)),
              Text('Many', style: HudText.regular(10, ChummeColors.textMuted)),
            ],
          ),
        ],
      ),
    ),
  );
}

/// While Circles load: a "Loading circles" pill, the legend's outline, and,
/// until the map itself has drawn, a planet silhouette (RN
/// `GlobeLoadingSkeleton`). Not a spinner over a blank screen.
class GlobeLoadingOverlay extends StatelessWidget {
  const GlobeLoadingOverlay({
    super.key,
    required this.showPlanet,
    required this.planetDiameter,
    required this.legendBottom,
  });

  final bool showPlanet;

  /// How wide the globe opens, so the silhouette hands over to the real map
  /// without a jump in size.
  final double planetDiameter;
  final double legendBottom;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final planet = planetDiameter;
    return IgnorePointer(
      child: ChummeSkeleton(
        label: 'Loading circles',
        child: Stack(
          children: [
            if (showPlanet) ...[
              const Positioned.fill(child: ColoredBox(color: ChummePalette.globeSpace)),
              Positioned.fill(
                child: OverflowBox(
                  maxWidth: planet,
                  maxHeight: planet,
                  child: Container(
                    width: planet,
                    height: planet,
                    decoration: BoxDecoration(color: c.surfaceCard, shape: BoxShape.circle),
                  ),
                ),
              ),
            ],
            Positioned(
              // Below the header, which the globe runs under.
              top: MediaQuery.paddingOf(context).top + ChummeSpace.s4,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: ChummeColors.glassSurfaceStrong,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: ChummeColors.hairlineLight),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 5,
                    children: [
                      for (var i = 0; i < 3; i++)
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: ChummeColors.pink300,
                            shape: BoxShape.circle,
                          ),
                        ),
                      const SizedBox(width: 3),
                      Text(
                        'Loading circles',
                        style: HudText.regular(12, ChummeColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: ChummeSpace.s3,
              bottom: legendBottom,
              child: Container(
                width: heatLegendW,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: _legendShell(),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 5,
                  children: [
                    ChummeSkeletonBar(width: 84, height: 9),
                    ChummeSkeletonBar(height: 6),
                    ChummeSkeletonBar(height: 8),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// No Circles anywhere yet: say so on the globe, with a way to start one
/// (RN `GlobeEmptyState`).
class GlobeEmptyCard extends StatelessWidget {
  const GlobeEmptyCard({super.key, this.onCreate});

  final VoidCallback? onCreate;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: BoxDecoration(
        color: ChummeColors.glassSurfaceStrong,
        borderRadius: BorderRadius.circular(ChummeRadius.lg),
        border: Border.all(color: ChummeColors.hairlineLight),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          const Icon(PhosphorIconsRegular.planet, size: 28, color: ChummeColors.pink300),
          Text('No circles yet', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          Text(
            "Start the first one and it'll show up here on the globe.",
            textAlign: TextAlign.center,
            style: t.bodySmall?.copyWith(color: ChummeColors.textMuted),
          ),
          if (onCreate != null)
            Padding(
              padding: const EdgeInsets.only(top: ChummeSpace.s2),
              child: ChummeButton(label: 'Start a circle', onPressed: onCreate),
            ),
        ],
      ),
    );
  }
}
