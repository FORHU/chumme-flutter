import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/color_utils.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/room_category.dart';

/// Fallback Circle colours, by list position, for Circles created without a
/// theme. RN `constants/communityColors.ts`, which the globe uses the same way.
const communityPresetColors = [
  Color(0xFFA53860),
  Color(0xFFEF88AD),
  Color(0xFF670D2F),
  Color(0xFFF4C2A0),
  Color(0xFF8B3A52),
  Color(0xFFD14D8C),
  Color(0xFFB03D6B),
  Color(0xFFEF5EAD),
  Color(0xFFFF8F50),
  Color(0xFFFFAD7A),
  Color(0xFFFFCBA4),
  Color(0xFFFFBC8F),
];

/// A Circle's theme colour, or a preset picked by its list position like the
/// RN globe (`useCommunityGeo`).
Color circleColor(RoomCategory category, int index) =>
    parseHexColor(category.colorHex) ?? communityPresetColors[index % communityPresetColors.length];

/// 1234 → "1,234" (RN `toLocaleString()` in en).
String formatMembers(int count) {
  final digits = count.toString();
  final grouped = digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return '$grouped ${count == 1 ? 'member' : 'members'}';
}

/// One Circle or room in a list: art, name, member count. The list-view
/// stand-in for RN's globe callout rows (`CalloutRow`).
class CircleRow extends StatelessWidget {
  const CircleRow({
    super.key,
    required this.name,
    required this.membersCount,
    required this.color,
    required this.fallbackEmoji,
    required this.onPressed,
    this.onLongPress,
    this.longPressHint,
    this.imageUrl,
    this.emojiIcon,
    this.tag,
    this.isLive = false,
  });

  final String name;
  final int membersCount;

  /// The Circle's theme colour; tints the art's frame.
  final Color color;
  final String? imageUrl;
  final String? emojiIcon;

  /// Shown when there's no image and no [emojiIcon]: 🌍 for a Circle, 🎤 for a
  /// room, as in RN.
  final String fallbackEmoji;

  /// Shown after the member count, e.g. the Circle's first tag.
  final String? tag;
  final bool isLive;
  final VoidCallback onPressed;

  /// Delete, for whoever may (the server decides).
  final VoidCallback? onLongPress;
  final String? longPressHint;

  @override
  Widget build(BuildContext context) {
    final subtitle = [
      formatMembers(membersCount),
      if (tag != null && tag!.isNotEmpty) tag,
    ].join(' · ');
    return ChummeListCard(
      title: name,
      subtitle: subtitle,
      icon: CircleArt(imageUrl: imageUrl, emoji: emojiIcon ?? fallbackEmoji, color: color),
      // Replaces the chevron: a live room says so instead.
      trailing: isLive ? const ChummeBadge(label: 'Live', tone: ChummeBadgeTone.live) : null,
      onPressed: onPressed,
      onLongPress: onLongPress,
      longPressHint: longPressHint,
    );
  }
}

/// A Circle's or room's picture, or its emoji, in a frame tinted with its
/// colour. 44 in lists; the globe's compact rows use a smaller [size].
class CircleArt extends StatelessWidget {
  const CircleArt({
    super.key,
    required this.imageUrl,
    required this.emoji,
    required this.color,
    this.size = 44,
  });

  final String? imageUrl;
  final String emoji;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = Center(
      child: Text(
        emoji,
        textScaler: TextScaler.noScaling,
        style: TextStyle(fontSize: size * 0.45),
      ),
    );
    final url = imageUrl;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(size < 36 ? 3 : ChummeRadius.sm),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: url == null
            ? fallback
            : Image(
                image: ResizeImage.resizeIfNeeded(
                  (_size * MediaQuery.devicePixelRatioOf(context)).round(),
                  null,
                  CachedNetworkImageProvider(url),
                ),
                fit: BoxFit.cover,
                cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
                errorBuilder: (_, _, _) => fallback,
                frameBuilder: (_, child, frame, sync) => sync || frame != null
                    ? child
                    : ColoredBox(color: context.chumme.colors.surfaceCard),
              ),
      ),
    );
  }
}
