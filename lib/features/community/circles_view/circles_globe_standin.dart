import 'package:flutter/material.dart';

import 'circles_palette.dart';

/// A flat stand-in planet over the map until its style is in, so the stock map
/// never flashes. Fades out once [ready]; it comes back while the style
/// reloads for a new light/dark mode.
class CirclesGlobeStandIn extends StatelessWidget {
  const CirclesGlobeStandIn({
    super.key,
    required this.ready,
    required this.padding,
    required this.diameter,
  });

  final bool ready;
  final EdgeInsets padding;
  final double diameter;

  @override
  Widget build(BuildContext context) {
    final d1 = CirclesColors.of(context);
    return Positioned.fill(
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: ready ? 0 : 1,
          duration: const Duration(milliseconds: 300),
          child: ColoredBox(
            color: d1.space,
            child: Padding(
              padding: padding,
              child: Center(
                child: Container(
                  width: diameter,
                  height: diameter,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: d1.ocean),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
