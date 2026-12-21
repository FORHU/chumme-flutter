import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// How much of the screen's height a tall video may take in the feed.
const feedMediaMaxHeightFactor = 0.85;

/// A tall video is never narrower than this on a phone held upright, however
/// short the phone.
const _portraitMinWidth = 230.0;

/// A video of [aspectRatio] run edge to edge across the [maxWidth] it really
/// has, until it's [feedMediaMaxHeightFactor] of the screen tall, or
/// [maxHeight] if that's less.
///
/// A short phone still gets at least [_portraitMinWidth]; a window wider than
/// it's tall goes by its height alone.
Size feedMediaSize(
  BuildContext context, {
  required double maxWidth,
  required double aspectRatio,
  double? maxHeight,
}) {
  final window = MediaQuery.sizeOf(context);
  final byHeight =
      math.min(window.height * feedMediaMaxHeightFactor, maxHeight ?? double.infinity) *
      aspectRatio;
  final wanted = window.height > window.width ? math.max(byHeight, _portraitMinWidth) : byHeight;
  final width = math.min(wanted, maxWidth).floorToDouble();
  return Size(width, (width / aspectRatio).roundToDouble());
}
