import '../../../../ds/tokens.dart';

/// Design 02's own colours on top of Design 01's: warmer maroon tones for the
/// search pill and the region cards.
abstract final class D2Colors {
  static const field = ChummePalette.circlesField;
  static const fieldBorder = ChummePalette.circlesFieldBorder;
  static const fieldButton = ChummePalette.circlesFieldBorder;
  static const card = ChummePalette.circlesCard;
  static const cardBorder = ChummePalette.circlesCardBorder;
  static const hint = ChummePalette.circlesHint;

  /// Region badges by rank.
  static const ranks = [
    ChummePalette.circlesBrick, // brick
    ChummePalette.circlesCopper, // copper
    ChummePalette.circlesOchre, // ochre
    ChummePalette.circlesTeal, // teal
    ChummePalette.circlesSteel, // steel
    ChummePalette.circlesPlum, // plum
  ];
}
