import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/api/error_message.dart';
import '../../../core/logging/logger.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/music_repository.dart';
import '../providers/player_controller.dart';
import '../widgets/collection_view.dart';
import 'song_details_screen.dart';

/// Where a shared song link lands (`chumme://song/<id>`): loads the song,
/// plays it and shows the full-screen player. RN `app/song/[id].tsx`.
class SharedSongScreen extends ConsumerStatefulWidget {
  const SharedSongScreen({super.key, required this.songId});

  final String songId;

  @override
  ConsumerState<SharedSongScreen> createState() => _SharedSongScreenState();
}

class _SharedSongScreenState extends ConsumerState<SharedSongScreen> {
  bool _playing = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final track = await ref.read(musicRepositoryProvider).track(widget.songId);
      if (!mounted) return;
      ref.read(playerProvider.notifier).setTrack(track);
      setState(() => _playing = true);
    } on Object catch (e) {
      Log.warn('[SharedSong] Could not load song ${widget.songId}: $e');
      if (mounted) setState(() => _error = e);
    }
  }

  void _retry() {
    setState(() => _error = null);
    unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    if (_playing) return const SongDetailsScreen();
    final error = _error;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.all(ChummeSpace.s4),
                child: BackHeaderButton(onPressed: () => context.pop()),
              ),
            ),
            Expanded(
              child: error == null
                  // The cover and title the song's page opens with.
                  ? const ChummeSkeleton(
                      label: 'Loading song',
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Flexible, so the square fits a landscape screen.
                            Flexible(
                              child: AspectRatio(
                                aspectRatio: 1,
                                child: ChummeSkeletonBar(radius: 8),
                              ),
                            ),
                            SizedBox(height: 18),
                            ChummeSkeletonBar(width: 200, height: 22),
                            SizedBox(height: ChummeSpace.s2),
                            ChummeSkeletonBar(width: 120, height: 14),
                          ],
                        ),
                      ),
                    )
                  : ChummeStateView(
                      icon: PhosphorIconsFill.warningCircle,
                      title: "This song isn't available",
                      subtitle: errorMessage(error),
                      onRetry: _retry,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
