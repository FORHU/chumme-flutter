import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/circles_providers.dart';
import 'design01_palette.dart';
import 'design01_widgets.dart';
import 'globe_design_logic.dart';

/// Design 01 of the Circles tab: a big title, tag chips, a minimalist globe
/// with a subtle heat wash, and an "In view" carousel of the Circles on
/// screen.
class Design01CirclesView extends GlobeDesignView {
  const Design01CirclesView({
    super.key,
    required super.onSearch,
    required super.onCreate,
    required super.onOpenRooms,
    required super.onDelete,
    super.focusRequest,
  });

  @override
  ConsumerState<Design01CirclesView> createState() => _Design01CirclesViewState();
}

class _Design01CirclesViewState extends ConsumerState<Design01CirclesView>
    with GlobeDesignLogic<Design01CirclesView> {
  /// The pick shows on the zoomed-out bottom here, so the globe just turns.
  @override
  bool get zoomOnPick => false;

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesProvider);
    prepare(categories.value ?? const []);
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return ColoredBox(
      color: D1Colors.ground,
      child: Stack(
        children: [
          Column(
            children: [
              Expanded(child: globeArea(categories, lift: 80)),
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
                    child: D1Header(onSearch: widget.onSearch, onCreate: widget.onCreate),
                  ),
                  const SizedBox(height: 16),
                  D1TagChips(tags: tags, selected: tag, onSelect: (t) => setState(() => tag = t)),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: RepaintBoundary(child: inViewSheet(context, bottomInset)),
          ),
        ],
      ),
    );
  }
}
