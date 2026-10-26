import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../globe/globe_style.dart';
import '../../providers/circles_providers.dart';
import '../design01/design01_palette.dart';
import '../design01/globe_design_logic.dart';
import '../design01/minimal_globe_style.dart';
import 'design02_widgets.dart';
import 'regions.dart';

/// Design 02 of the Circles tab: Design 01's globe with stronger heat, a
/// search pill for a header, and a bottom that follows the zoom: "Top
/// regions" while the whole globe shows, the "In view" sheet once zoomed in.
///
/// The heat stands in for the dots while zoomed out, as on the main globe.
class Design02CirclesView extends GlobeDesignView {
  const Design02CirclesView({
    super.key,
    required super.onSearch,
    required super.onCreate,
    required super.onOpenRooms,
    required super.onDelete,
    super.focusRequest,
  });

  @override
  ConsumerState<Design02CirclesView> createState() => _Design02CirclesViewState();
}

class _Design02CirclesViewState extends ConsumerState<Design02CirclesView>
    with GlobeDesignLogic<Design02CirclesView> {
  /// Under the heat a Circle has no dot, so a pick flies in to where the
  /// dots are solid, as on the main globe.
  @override
  double get pickZoom => GlobeConfig.focusZoom;

  bool _zoomedOut = true;

  List<RegionSummary> _regions = const [];
  Object? _regionsFrom;

  List<RegionSummary> get _currentRegions {
    if (!identical(_regionsFrom, filtered)) {
      _regionsFrom = filtered;
      _regions = summariseRegions(filtered);
    }
    return _regions;
  }

  Future<void> _filter() async {
    final picked = await showTagFilter(context, tags: tags, current: tag);
    if (mounted && picked != tag) setState(() => tag = picked);
  }

  void _showRegion(RegionSummary summary) {
    final r = summary.region;
    unawaited(globeKey.currentState?.flyTo(r.lng, r.lat, zoom: r.zoom));
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesProvider);
    prepare(categories.value ?? const []);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    // Without a globe there's no zoom to follow: keep the regions up.
    final zoomedOut = _zoomedOut || !GlobeDesignLogic.globeAvailable;

    return ColoredBox(
      color: D1Colors.ground,
      child: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: globeArea(
                  categories,
                  heat: GlobeHeat.strong,
                  // Higher than Design 01's: the create button floats over it too.
                  lift: 100,
                  // Main's model: heat while zoomed out, dots close in.
                  heatHandover: true,
                  onZoomedOutChanged: (out) => setState(() => _zoomedOut = out),
                ),
              ),
              // The globe runs on under the floating cards.
              SizedBox(height: bottomInset),
            ],
          ),
          // The header floats see-through over the globe; its height keeps
          // the globe fitted below it.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            // Its own layer, so it isn't repainted with the panels below.
            child: RepaintBoundary(
              key: headerKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SafeArea(
                    bottom: false,
                    child: D2SearchHeader(
                      onSearch: widget.onSearch,
                      onFilter: _filter,
                      filtered: tag != null,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: RepaintBoundary(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 16, bottom: 4),
                    child: D2StartCircleButton(onPressed: widget.onCreate),
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    switchInCurve: Curves.easeOutCubic,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SizeTransition(
                        sizeFactor: animation,
                        alignment: Alignment.bottomCenter,
                        child: child,
                      ),
                    ),
                    child: zoomedOut
                        ? D2TopRegions(
                            key: const ValueKey('regions'),
                            regions: _currentRegions,
                            onSelect: _showRegion,
                            bottomInset: bottomInset,
                          )
                        : KeyedSubtree(
                            key: const ValueKey('in-view'),
                            child: inViewSheet(context, bottomInset),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
