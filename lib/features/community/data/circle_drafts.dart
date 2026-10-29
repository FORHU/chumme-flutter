import 'dart:math' as math;

import 'package:flutter/painting.dart' show Color;

import '../../../core/api/json.dart';

/// A Circle's or room's colour theme (RN `ColorPicker` `COLOR_PRESETS`): the
/// primary paints its dot, plate and row; the API stores all three.
class ColorTheme {
  const ColorTheme(this.id, this.name, this.primary, this.secondary, this.gradient);

  final String id;
  final String name;
  final String primary;
  final String secondary;
  final List<String> gradient;

  Color get color => Color(int.parse('FF${primary.substring(1)}', radix: 16));

  Json toJson() => {'primary': primary, 'secondary': secondary, 'gradient': gradient};
}

/// Same order and ids as RN. RN preselects index 3, Sunset Blaze.
const colorThemes = [
  ColorTheme('cyberpunk', 'Cyberpunk', '#FF007F', '#7928CA', ['#FF007F', '#7928CA', '#00DFD8']),
  ColorTheme('violet', 'Electric Violet', '#8A2BE2', '#4A00E0', ['#8A2BE2', '#6A00F4', '#8900F2']),
  ColorTheme('aurora', 'Aurora Glow', '#00F2FE', '#4FACFE', ['#00F2FE', '#4FACFE', '#00C6FF']),
  ColorTheme('sunset', 'Sunset Blaze', '#FF416C', '#FF4B2B', ['#FF416C', '#FF4B2B', '#FF7E5F']),
  ColorTheme('gold', 'Obsidian Gold', '#F7971E', '#FFD200', ['#F7971E', '#FFD200', '#FF8000']),
  ColorTheme('rosegold', 'Rose Gold', '#F45C43', '#EB3349', ['#F45C43', '#EB3349', '#FF85A2']),
  ColorTheme('acidmint', 'Acid Mint', '#11998E', '#38EF7D', ['#11998E', '#38EF7D', '#00F5A0']),
  ColorTheme('midnight', 'Midnight Aura', '#61045F', '#AA076B', ['#61045F', '#AA076B', '#9D30FF']),
  ColorTheme('solar', 'Solar Flare', '#FF512F', '#DD2476', ['#FF512F', '#DD2476', '#FF8000']),
  ColorTheme('cosmic', 'Cosmic Indigo', '#667EEA', '#764BA2', ['#667EEA', '#764BA2', '#9D30FF']),
];

const defaultColorTheme = 'sunset';

/// RN `EmojiPicker` options, in order.
const circleEmojis = [
  '🎵', '🎮', '🎨', '⚽', '💻', '✈️', '📚', '🎬', '🍕', '☕', '🌍', '💼', '🏋️', '🎭', '🎸', '🚀', //
  '💡', '📱', '🎯', '🌟', '🔥', '💎', '🎪', '🏆', '🎓', '💰', '🎁', '🌈', '⚡', '🎉', '❤️',
];

/// RN `CategoryTrait`.
enum CircleTrait {
  none('NONE', 'None'),
  communities('COMMUNITIES', 'Communities'),
  entertainment('ENTERTAINMENT', 'Entertainment');

  const CircleTrait(this.api, this.label);
  final String api;
  final String label;
}

/// Who can see and enter a Circle.
enum CircleVisibility {
  /// On the globe for everyone, open to everyone.
  public('PUBLIC', 'Public', 'Anyone can find and join it.'),

  /// On the globe for everyone, but entering takes the code its owner holds.
  private('PRIVATE', 'Private', 'Anyone can find it; joining takes your code.'),

  /// Only the owner, and the people they let in, can see or enter it.
  personal('PERSONAL', 'Personal', 'Only you, and the people you let in.');

  const CircleVisibility(this.api, this.label, this.description);
  final String api;
  final String label;
  final String description;

  /// Circles from before visibility existed come back without one: public.
  static CircleVisibility fromApi(Object? value) =>
      values.firstWhere((v) => v.api == value, orElse: () => public);
}

const _codeAlphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
const circleCodeLength = 6;

/// A private Circle's code: six letters or numbers, like a private karaoke
/// room's.
String newCircleCode() {
  final random = math.Random.secure();
  return List.generate(
    circleCodeLength,
    (_) => _codeAlphabet[random.nextInt(_codeAlphabet.length)],
  ).join();
}

/// What the create-Circle form sends (RN `createCategory` input).
class NewCircle {
  const NewCircle({
    required this.name,
    required this.trait,
    required this.emoji,
    required this.theme,
    required this.country,
    this.visibility = CircleVisibility.public,
    this.code,
    this.note,
    this.position,
  });

  final String name;
  final CircleTrait trait;
  final CircleVisibility visibility;

  /// A private Circle's code ([newCircleCode]). The server keeps it as
  /// `keyPassword`, the field private karaoke rooms use for theirs.
  final String? code;
  final String emoji;
  final ColorTheme theme;

  /// ISO-2. Without it the globe can't place the Circle, so the form requires it.
  final String country;
  final String? note;

  /// An exact pin, which wins over the country centre on the globe.
  final ({double lng, double lat})? position;

  Json toJson() => {
    'isAd': false,
    'name': name,
    'traits': trait.api,
    // Left out for public, so an API without visibility still takes it.
    if (visibility != CircleVisibility.public) 'visibility': visibility.api,
    'keyPassword': ?code,
    'note': ?note,
    'emojiIcon': emoji,
    'colorSet': theme.toJson(),
    'targetCountries': [country],
    if (position case final p?) 'position': {'x': p.lng, 'y': p.lat},
  };
}

/// What the create-room form sends (RN `createSubcategory` input).
class NewRoom {
  const NewRoom({
    required this.name,
    required this.circleId,
    required this.ownerId,
    required this.theme,
    this.note,
  });

  final String name;
  final String circleId;
  final String ownerId;
  final ColorTheme theme;
  final String? note;

  Json toJson() => {
    'isAd': false,
    'name': name,
    'chummeCategoryId': circleId,
    'ownerId': ownerId,
    'note': ?note,
    'colorSet': theme.toJson(),
  };
}
