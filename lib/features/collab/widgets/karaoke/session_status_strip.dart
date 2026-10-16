import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../ds/chumme_theme.dart';
import '../../../../ds/tokens.dart';
import '../../../../ds/widgets/widgets.dart';
import '../../data/studio_events.dart';
import '../../data/studio_repository.dart';
import '../../providers/karaoke_state.dart';

const statusStripHeight = 32.0;

class _StripItem {
  const _StripItem(
    this.text, {
    this.icon,
    this.dot = false,
    this.spinner = false,
    this.actionLabel,
    this.onAction,
    this.urgent = false,
  });

  final String text;
  final IconData? icon;
  final bool dot;
  final bool spinner;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool urgent;
}

/// The single, always-reserved status line between the header and the lyrics.
/// It shows the one most important thing, in this order: reconnecting, upload
/// error + Retry, countdown, REC, uploading, merging, singer requests, preview,
/// then the role's context. Icon and text every time, never colour alone, and
/// it never floats over the lyrics. RN `SessionStatusStrip`.
class SessionStatusStrip extends StatelessWidget {
  const SessionStatusStrip({
    super.key,
    required this.role,
    required this.connected,
    required this.hasConnected,
    required this.uploadPhase,
    required this.uploadMessage,
    required this.isSaving,
    required this.isCountingDown,
    required this.countdownSeconds,
    required this.isRecording,
    required this.recordingTimeLabel,
    required this.performerNames,
    required this.participantCount,
    required this.hostName,
    required this.takeCount,
    required this.requests,
    required this.requestsOpen,
    required this.onToggleRequests,
    required this.isPreviewPlaying,
    required this.isPreparingPreview,
    required this.onStopPreview,
    required this.onRetryUpload,
  });

  final StudioRole role;

  /// False only inside a room whose socket is down.
  final bool connected;

  /// Tells the first connect from a drop.
  final bool hasConnected;
  final UploadPhase uploadPhase;
  final String uploadMessage;
  final bool isSaving;
  final bool isCountingDown;
  final int countdownSeconds;
  final bool isRecording;
  final String recordingTimeLabel;

  /// Who is recording now, for listeners.
  final List<String> performerNames;
  final int participantCount;
  final String? hostName;
  final int takeCount;
  final List<SingerRequest> requests;
  final bool requestsOpen;
  final VoidCallback onToggleRequests;
  final bool isPreviewPlaying;
  final bool isPreparingPreview;
  final VoidCallback onStopPreview;
  final VoidCallback onRetryUpload;

  _StripItem _pick() {
    final isPerformer = role != StudioRole.listener;

    if (!connected) {
      return _StripItem(
        hasConnected ? 'Reconnecting…' : 'Connecting to the room…',
        spinner: true,
        urgent: hasConnected,
      );
    }

    if (uploadPhase == UploadPhase.error && isPerformer) {
      return _StripItem(
        "Your take didn't upload",
        icon: PhosphorIconsBold.warningCircle,
        actionLabel: 'Retry',
        onAction: onRetryUpload,
        urgent: true,
      );
    }

    if (isCountingDown) {
      return _StripItem(
        isPerformer ? 'Starting in $countdownSeconds…' : 'Take starts in $countdownSeconds…',
        icon: PhosphorIconsBold.timer,
      );
    }

    if (isRecording && isPerformer) return _StripItem('REC  $recordingTimeLabel', dot: true);

    if (uploadPhase == UploadPhase.uploading && isPerformer) {
      return _StripItem(
        uploadMessage.isEmpty ? 'Uploading your take…' : uploadMessage,
        spinner: true,
      );
    }

    if (isSaving) return const _StripItem('Merging takes…', spinner: true);

    // Held back while a take runs (REC outranks it); returns once idle.
    if (role == StudioRole.producer && requests.isNotEmpty) {
      return _StripItem(
        requests.length == 1
            ? '${requests.first.userName} wants to sing'
            : '${requests.length} people want to sing',
        icon: PhosphorIconsBold.hand,
        actionLabel: requestsOpen ? 'Hide' : 'View',
        onAction: onToggleRequests,
      );
    }

    if (isPreparingPreview) return const _StripItem('Preparing preview…', spinner: true);

    if (isPreviewPlaying) {
      return _StripItem(
        'Playing preview',
        icon: PhosphorIconsBold.playCircle,
        actionLabel: 'Stop',
        onAction: onStopPreview,
      );
    }

    if (role == StudioRole.producer && takeCount > 0) {
      return _StripItem(
        takeCount == 1 ? 'Take ready' : '$takeCount takes ready',
        icon: PhosphorIconsBold.checkCircle,
      );
    }

    switch (role) {
      case StudioRole.singer:
        return uploadPhase == UploadPhase.complete
            ? _StripItem(
                'Your take was sent to ${hostName ?? 'the host'}',
                icon: PhosphorIconsBold.checks,
              )
            : _StripItem(
                hostName != null
                    ? "You're a singer · $hostName is hosting"
                    : "You're a singer · the host starts each take",
                icon: PhosphorIconsBold.microphone,
              );
      case StudioRole.listener:
        if (performerNames.isNotEmpty) {
          final who = performerNames.length == 1
              ? '${performerNames.first} is'
              : '${performerNames.length} people are';
          return _StripItem("$who singing · you're listening", icon: PhosphorIconsBold.eye);
        }
        return const _StripItem("Watching · you're a listener", icon: PhosphorIconsBold.eye);
      case StudioRole.producer:
        return _StripItem(
          "You're hosting · $participantCount in the room",
          icon: PhosphorIconsBold.microphone,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    final item = _pick();

    final iconColor = item.urgent ? c.pink300 : c.textSecondary;

    return Semantics(
      // The text and the button are separate nodes, so the button is still a
      // button; only the text is a live region.
      container: true,
      explicitChildNodes: true,
      child: Container(
        height: statusStripHeight,
        margin: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
        padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3),
        decoration: ShapeDecoration(
          color: c.surfaceCard,
          shape: StadiumBorder(side: BorderSide(color: c.borderSubtle)),
        ),
        child: Row(
          spacing: ChummeSpace.s2,
          children: [
            if (item.spinner)
              SizedBox.square(
                dimension: 14,
                child: CircularProgressIndicator(strokeWidth: 2, color: c.textSecondary),
              ),
            if (item.dot)
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(shape: BoxShape.circle, color: c.brandPrimary),
              ),
            if (item.icon != null) Icon(item.icon, size: 16, color: iconColor),
            Expanded(
              child: Semantics(
                liveRegion: true,
                label: item.text,
                child: ExcludeSemantics(
                  child: Text(
                    item.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.labelMedium?.copyWith(color: c.textPrimary),
                  ),
                ),
              ),
            ),
            if (item.actionLabel != null)
              ChummePressable(
                onPressed: item.onAction,
                focusShape: const StadiumBorder(),
                semanticLabel: item.actionLabel,
                // 24dp pill with slop up to a 44dp target in a 32dp strip.
                tapPadding: const EdgeInsets.symmetric(vertical: 10),
                child: Container(
                  height: 24,
                  padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3),
                  alignment: Alignment.center,
                  decoration: ShapeDecoration(
                    shape: const StadiumBorder(),
                    color: c.brandIconGradEnd,
                  ),
                  child: Text(
                    item.actionLabel!,
                    style: t.labelSmall?.copyWith(color: c.textOnBrand, letterSpacing: 0),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
