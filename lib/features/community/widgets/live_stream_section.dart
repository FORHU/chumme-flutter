import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../ds/tokens.dart';
import '../providers/inline_video.dart';
import 'link_preview/youtube_inline_player.dart';

/// The room's YouTube live stream above the chat, full width at 16:9, with a
/// bar to minimise it (RN chat-room `YoutubePlayer` + `playerToggle`). Pauses
/// and mutes under a voice note, like every other video in a room.
class LiveStreamSection extends ConsumerStatefulWidget {
  const LiveStreamSection({super.key, required this.videoId});

  final String videoId;

  @override
  ConsumerState<LiveStreamSection> createState() => _LiveStreamSectionState();
}

class _LiveStreamSectionState extends ConsumerState<LiveStreamSection> {
  bool _collapsed = false;

  @override
  Widget build(BuildContext context) {
    final silenced = ref.watch(inlineVideoSilencedProvider);
    return ColoredBox(
      color: ChummePalette.black,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!_collapsed)
            AspectRatio(
              aspectRatio: 16 / 9,
              child: YouTubeInlinePlayer(
                videoId: widget.videoId,
                aspectRatio: 16 / 9,
                silenced: silenced,
                onEnded: () {},
              ),
            ),
          Semantics(
            button: true,
            label: _collapsed ? 'Show live stream' : 'Minimize player',
            excludeSemantics: true,
            child: InkWell(
              onTap: () => setState(() => _collapsed = !_collapsed),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: ChummeSpace.s2),
                decoration: BoxDecoration(
                  color: ChummePalette.red600.withValues(alpha: 0.15),
                  border: Border(
                    bottom: BorderSide(color: ChummePalette.red600.withValues(alpha: 0.3)),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 6,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: ChummePalette.red300,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Text(
                      _collapsed ? '▶ Show Live Stream' : '▼ Minimize Player',
                      style: const TextStyle(
                        color: ChummePalette.white,
                        fontSize: ChummeType.bodySm,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
