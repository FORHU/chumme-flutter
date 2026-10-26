import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../ds/chumme_theme.dart';
import '../../../../ds/tokens.dart';
import '../../data/music_models.dart';
import '../../data/studio_repository.dart';
import '../artwork.dart';

/// "Song · Artist", or just the song.
String roomSongLine(Track song) =>
    song.artistLabel.isEmpty ? song.title : '${song.title} · ${song.artistLabel}';

/// One room: its song's cover, name, song and who's in it. Your own is
/// tinted, says so, and has Resume and a ⋯ menu.
class RoomRow extends StatelessWidget {
  const RoomRow({
    super.key,
    required this.studio,
    required this.song,
    required this.isOwner,
    required this.deleting,
    required this.onTap,
    required this.onMore,
  });

  final Studio studio;
  final Track? song;
  final bool isOwner;
  final bool deleting;
  final VoidCallback onTap;
  final VoidCallback onMore;

  static const _moreSize = 44.0;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    final isPrivate = studio.isPrivate;
    final singing = studio.activeMembers;
    final song = this.song;

    final songText = song != null
        ? roomSongLine(song)
        : (studio.hasSong ? null : 'No song picked yet');
    final status = isOwner
        ? '$singing here'
        : [
            singing == 0 ? 'Nobody singing yet' : '$singing singing',
            if (isPrivate) 'code needed' else 'by ${studio.ownerName ?? 'Unknown'}',
          ].join(' · ');

    final card = Semantics(
      button: true,
      label: [
        if (isOwner) 'Your room',
        '${isPrivate ? 'Private' : 'Public'} room: ${studio.name}',
        ?songText,
        status,
      ].join('. '),
      hint: isOwner
          ? 'Resumes this room'
          : (isPrivate ? 'Asks for the room code before joining' : 'Joins this room'),
      excludeSemantics: true,
      child: Material(
        color: isOwner
            ? c.brandPrimary.withValues(alpha: 0.10)
            : c.textPrimary.withValues(alpha: 0.04),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: isOwner
                ? c.brandPrimary.withValues(alpha: 0.30)
                : c.textPrimary.withValues(alpha: 0.06),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              spacing: 12,
              children: [
                Artwork(
                  imageUrl: song?.coverUrl,
                  size: 56,
                  radius: 12,
                  fallbackKey: song?.title ?? studio.name,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Row(
                        spacing: 6,
                        children: [
                          Flexible(
                            child: Text(
                              studio.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.titleSmall?.copyWith(fontSize: ChummeType.body),
                            ),
                          ),
                          if (isPrivate)
                            Icon(PhosphorIconsBold.lock, size: 14, color: c.textSecondary),
                        ],
                      ),
                      if (songText != null)
                        Text(
                          songText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.bodySmall?.copyWith(
                            color: c.textSecondary,
                            fontSize: ChummeType.bodySm,
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: isOwner
                            // Resume leaves this column narrow, so the head
                            // count drops below the badge rather than clip.
                            ? Wrap(
                                spacing: 8,
                                runSpacing: 2,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: c.brandPrimary.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(ChummeRadius.pill),
                                    ),
                                    child: Text(
                                      'Your room',
                                      style: t.labelSmall?.copyWith(
                                        color: c.brandPrimary,
                                        fontSize: ChummeType.bodySm,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    status,
                                    style: t.bodySmall?.copyWith(
                                      color: c.textMuted,
                                      fontSize: ChummeType.bodySm,
                                    ),
                                  ),
                                ],
                              )
                            : Row(
                                spacing: 6,
                                children: [
                                  if (singing > 0)
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: const BoxDecoration(
                                        color: ChummePalette.mint400,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  Flexible(
                                    child: Text(
                                      status,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: t.bodySmall?.copyWith(
                                        color: c.textMuted,
                                        fontSize: ChummeType.bodySm,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
                if (isOwner) ...[
                  // Part of the card's tap; the label is all it adds.
                  Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
                    alignment: Alignment.center,
                    decoration: ShapeDecoration(
                      shape: const StadiumBorder(),
                      color: chumme.fills.brandBtn,
                    ),
                    child: Text(
                      'Resume',
                      style: t.labelLarge?.copyWith(
                        fontSize: ChummeType.body,
                        color: c.textOnBrand,
                      ),
                    ),
                  ),
                  // Room for the ⋯ button laid over the card, past the
                  // card's padding and this row's gap.
                  const SizedBox(width: _moreSize - 20),
                ] else
                  Icon(PhosphorIconsBold.caretRight, size: 20, color: c.textMuted),
              ],
            ),
          ),
        ),
      ),
    );

    if (!isOwner) return card;

    // The ⋯ button is a sibling of the card, not inside it: the card's
    // semantics swallow everything under them, and it must stay its own
    // control.
    return Stack(
      children: [
        card,
        Positioned(
          right: 2,
          top: 0,
          bottom: 0,
          child: Center(
            child: deleting
                ? const SizedBox.square(
                    dimension: _moreSize,
                    child: Center(
                      child: SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  )
                : IconButton(
                    tooltip: 'More options for ${studio.name}',
                    onPressed: onMore,
                    constraints: const BoxConstraints.tightFor(width: _moreSize, height: _moreSize),
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      PhosphorIconsBold.dotsThreeVertical,
                      size: 20,
                      color: c.textSecondary,
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}
