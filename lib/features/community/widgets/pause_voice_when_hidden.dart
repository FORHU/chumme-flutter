import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/inline_video.dart';
import '../providers/voice_playback.dart';
import '../providers/voice_recording.dart';

/// Pauses the voice note playing, and abandons a take being recorded.
///
/// Leaving mid-take abandons it: the mic mustn't stay open for a screen
/// that's out of sight, and the time limit would post the clip there.
void silenceVoice(WidgetRef ref) {
  if (ref.exists(voicePlaybackProvider)) ref.read(voicePlaybackProvider.notifier).pause();
  if (ref.exists(voiceRecordingProvider)) ref.read(voiceRecordingProvider.notifier).cancel();
}

/// Pauses voice playback, and abandons a voice take, when the room, or a post
/// open over it, goes out of sight. Switching tabs keeps both mounted (RN
/// pauses on blur for the same reason), and a clip shouldn't carry on over
/// another tab or with the app in the background.
///
/// Back in the foreground it calls [onResume]: the media links may have run
/// out while it was away.
class PauseVoiceWhenHidden extends ConsumerStatefulWidget {
  const PauseVoiceWhenHidden({super.key, required this.child, this.onResume});

  final Widget child;
  final VoidCallback? onResume;

  @override
  ConsumerState<PauseVoiceWhenHidden> createState() => _PauseVoiceWhenHiddenState();
}

class _PauseVoiceWhenHiddenState extends ConsumerState<PauseVoiceWhenHidden> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: _pause, onResume: () => widget.onResume?.call());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // go_router turns tickers off in the tabs that aren't showing. This runs
    // mid-build, where providers can't change, so the pause waits a frame.
    if (!TickerMode.valuesOf(context).enabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _pause());
    }
  }

  void _pause() {
    if (!mounted) return;
    silenceVoice(ref);
    if (ref.exists(inlineVideoProvider)) {
      final open = ref.read(inlineVideoProvider);
      if (open != null) ref.read(inlineVideoProvider.notifier).stop(open);
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
