import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/logging/logger.dart';
import '../../../ds/tokens.dart';
import '../../community/widgets/community_state_view.dart';
import '../data/studio_repository.dart';
import '../widgets/collab_loading_splash.dart';
import '../widgets/collection_view.dart';

/// Where a room invite link lands: joins the room, then opens it as a guest in
/// place of this screen, so leaving the room lands on the Room Browser.
///
/// RN `app/(tabs)/collaboration/join-private-room.tsx` opens the lobby, which
/// isn't in use here; this goes where the Room Browser's join goes. If the
/// join fails, RN falls back to its code keypad; this says why, with Retry.
class JoinRoomLinkScreen extends ConsumerStatefulWidget {
  const JoinRoomLinkScreen({super.key, required this.studioId, this.code});

  final String studioId;

  /// The room's code. Public rooms have none.
  final String? code;

  @override
  ConsumerState<JoinRoomLinkScreen> createState() => _JoinRoomLinkScreenState();
}

class _JoinRoomLinkScreenState extends ConsumerState<JoinRoomLinkScreen> {
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_join());
  }

  Future<void> _join() async {
    try {
      await ref.read(studioRepositoryProvider).join(widget.studioId, keyPassword: widget.code);
      if (!mounted) return;
      context.pushReplacement(
        Routes.lyricsRecordingLocation(studioId: widget.studioId, keyPassword: widget.code),
      );
    } on Object catch (e) {
      Log.warn('[JoinRoomLink] Failed to join room ${widget.studioId}: $e');
      if (mounted) setState(() => _error = e);
    }
  }

  void _retry() {
    setState(() => _error = null);
    unawaited(_join());
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    if (error == null) return const Scaffold(body: CollabLoadingSplash());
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
              child: CommunityStateView(
                icon: PhosphorIconsFill.warningCircle,
                title: "Couldn't join the room",
                subtitle: error is ApiException
                    ? error.message
                    : 'This invite link may no longer be valid.',
                onRetry: _retry,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
