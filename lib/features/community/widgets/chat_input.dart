import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/files/device_files.dart';
import '../../../core/network/connectivity.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/dialogs.dart';
import '../../../ds/toast.dart';
import '../../../ds/tokens.dart';
import '../data/chat_limits.dart';
import '../data/room_message.dart';
import '../providers/chat_room_controller.dart' show VideoUpload;
import '../providers/voice_playback.dart';
import '../providers/voice_recording.dart';
import 'klipy_picker_sheet.dart';
import 'video_upload_bar.dart';

/// RN `INPUT_LIMITS.chatMessage.max`.
const chatMessageMaxLength = 2000;

/// Text and voice composer with the reply preview. Port of RN
/// `modules/community/components/ChatInput.tsx`.
///
/// Sending is refused while the room isn't joined, and the text stays in the
/// box to send once the room is back. With nothing typed, the mic records a
/// voice note instead.
class ChatInput extends ConsumerStatefulWidget {
  const ChatInput({
    super.key,
    required this.isJoined,
    required this.onSend,
    required this.onSendVoice,
    required this.onSendVideo,
    this.videoUpload,
    this.onCancelVideoUpload,
    this.isCommunityAdmin = false,
    this.isConnected = false,
    this.joinError,
    this.replyingTo,
    this.onCancelReply,
    this.onSendKlipy,
    this.onPickPhoto,
    this.hintText = 'Message...',
  });

  /// The photo button, for a Community Admin. Null hides it.
  final VoidCallback? onPickPhoto;

  /// The empty box's placeholder once the room is joined.
  final String hintText;

  final bool isJoined;

  /// Sends a GIF or sticker picked from KLIPY. Returns whether it went out.
  /// Null hides the GIF button (no KLIPY key in this build).
  final bool Function(KlipyPick pick)? onSendKlipy;

  /// The Circle's creator: video uploads and longer voice notes.
  final bool isCommunityAdmin;

  /// With [joinError], picks what the not-joined notice says.
  final bool isConnected;
  final String? joinError;

  /// Returns whether the message went out. The box clears only if it did.
  final bool Function(String text) onSend;

  /// Uploads and sends a recorded take. Returns null once sent, or why not.
  final Future<String?> Function(VoiceTake take) onSendVoice;

  /// Uploads and sends a picked video. Returns null once sent, or why not.
  final Future<String?> Function(PickedVideo video) onSendVideo;

  /// How far the video [onSendVideo] started has got, while it uploads.
  final VideoUpload? videoUpload;
  final VoidCallback? onCancelVideoUpload;

  /// The message the next send replies to, shown above the box.
  final RoomMessage? replyingTo;
  final VoidCallback? onCancelReply;

  @override
  ConsumerState<ChatInput> createState() => _ChatInputState();
}

class _ChatInputState extends ConsumerState<ChatInput> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  /// A take or video is being uploaded and sent.
  bool _isUploading = false;
  bool _uploadingVideo = false;

  @override
  void didUpdateWidget(ChatInput old) {
    super.didUpdateWidget(old);
    // Choosing Reply means you're about to type.
    final reply = widget.replyingTo;
    if (reply != null && reply.id != old.replyingTo?.id) _focus.requestFocus();
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// RN says "Reconnecting…" whenever the room isn't joined, which reads
  /// wrong while the socket is up and the join is pending or refused.
  String _notJoinedReason(bool isOnline) {
    if (!isOnline) return 'No internet connection — messages can’t be sent';
    if (!widget.isConnected) return 'Reconnecting… messages can’t be sent yet';
    final error = widget.joinError;
    if (error != null) return 'Couldn’t join this room: $error';
    return 'Joining room… messages can’t be sent yet';
  }

  void _send() {
    if (widget.onSend(_text.text)) _text.clear();
  }

  void _showMessage(String text) => showChummeToast(context, text);

  Future<void> _onMicPressed() async {
    final recording = ref.read(voiceRecordingProvider.notifier);
    if (ref.read(voiceRecordingProvider).isActive) {
      final take = await recording.finish();
      if (take != null) await _sendTake(take);
      return;
    }
    // A clip playing over the take would be recorded into it.
    if (ref.exists(voicePlaybackProvider)) await ref.read(voicePlaybackProvider.notifier).pause();
    final maxDuration = widget.isCommunityAdmin
        ? communityAdminVoiceMaxDuration
        : communityMemberVoiceMaxDuration;
    final started = await recording.start(onAutoStop: _sendTake, maxDuration: maxDuration);
    if (!started && mounted && !ref.read(voiceRecordingProvider).isActive) {
      _showMessage('Microphone access is needed to record a voice message.');
    }
  }

  Future<void> _onVideoPressed() async {
    if (!widget.isJoined || _isUploading || ref.read(voiceRecordingProvider).isActive) return;
    if (ref.exists(voicePlaybackProvider)) await ref.read(voicePlaybackProvider.notifier).pause();
    setState(() {
      _isUploading = true;
      _uploadingVideo = true;
    });

    PickedVideo? video;
    try {
      video = await ref.read(videoPickerDeviceProvider).pick();
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() {
        _isUploading = false;
        _uploadingVideo = false;
      });
      _showMessage(e.message);
      return;
    } on Object {
      if (!mounted) return;
      setState(() {
        _isUploading = false;
        _uploadingVideo = false;
      });
      _showMessage('Could not add video.');
      return;
    }
    if (!mounted) return;
    // A longer clip is sent anyway and the server keeps its first 30 seconds;
    // said up front, so the cut isn't a surprise. The composer stops showing
    // the upload while it asks.
    if (video == null || video.duration > communityAdminVideoMaxDuration) {
      setState(() {
        _isUploading = false;
        _uploadingVideo = false;
      });
      if (video == null || !await confirmVideoTrim(context, video.duration)) return;
      if (!mounted) return;
      setState(() {
        _isUploading = true;
        _uploadingVideo = true;
      });
    }

    final error = await widget.onSendVideo(video);
    if (!mounted) return;
    setState(() {
      _isUploading = false;
      _uploadingVideo = false;
    });
    if (error != null) _showMessage(error);
  }

  Future<void> _onGifPressed() async {
    final send = widget.onSendKlipy;
    if (send == null || !widget.isJoined) return;
    _focus.unfocus();
    final pick = await showKlipyPicker(context);
    if (pick == null || !mounted) return;
    if (!send(pick)) _showMessage('You’re offline. Try again once you reconnect.');
  }

  Future<void> _sendTake(VoiceTake take) async {
    if (!mounted) {
      take.discard();
      return;
    }
    setState(() {
      _isUploading = true;
      _uploadingVideo = false;
    });
    final error = await widget.onSendVoice(take);
    if (!mounted) return;
    setState(() => _isUploading = false);
    if (error != null) _showMessage(error);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final light = Theme.brightnessOf(context) == Brightness.light;
    final isOnline = ref.watch(isOnlineProvider).value ?? true;
    final recording = ref.watch(voiceRecordingProvider);
    final caption = t.bodySmall?.copyWith(color: c.textPrimary.withValues(alpha: 0.6));

    return Padding(
      padding: const EdgeInsets.all(ChummeSpace.s4),
      child: ValueListenableBuilder(
        valueListenable: _text,
        builder: (context, value, _) {
          final hasText = value.text.trim().isNotEmpty;
          final canSend = widget.isJoined && hasText;
          final canRecord = widget.isJoined && !_isUploading;
          final reply = widget.replyingTo;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (reply != null) _ReplyPreview(message: reply, onCancel: widget.onCancelReply),
              if (recording.isRecording)
                _RecordingBar(remaining: recording.remaining ?? Duration.zero),
              if (widget.videoUpload case final upload?)
                VideoUploadBar(upload: upload, onCancel: widget.onCancelVideoUpload),
              // Not while recording: one status line at a time.
              if (!widget.isJoined && !recording.isActive)
                Semantics(
                  liveRegion: true,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: ChummeSpace.s2),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: ChummeSpace.s2,
                      children: [
                        // Amber: a wait, not an error.
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            color: ChummePalette.orange400,
                            shape: BoxShape.circle,
                          ),
                          child: SizedBox.square(dimension: 8),
                        ),
                        Flexible(child: Text(_notJoinedReason(isOnline), style: caption)),
                      ],
                    ),
                  ),
                ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: light ? c.surfaceCard : ChummePalette.grey920,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: c.hairlineLight),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (widget.onPickPhoto case final pickPhoto?)
                      SizedBox.square(
                        dimension: 48,
                        child: IconButton(
                          tooltip: 'Share a photo',
                          onPressed: widget.isJoined && !_isUploading && !recording.isActive
                              ? pickPhoto
                              : null,
                          color: c.textPrimary.withValues(alpha: 0.5),
                          disabledColor: c.textPrimary.withValues(alpha: 0.2),
                          icon: const Icon(PhosphorIconsRegular.image, size: 22),
                        ),
                      ),
                    if (widget.isCommunityAdmin)
                      SizedBox.square(
                        dimension: 48,
                        child: IconButton(
                          tooltip: 'Upload video',
                          onPressed: widget.isJoined && !_isUploading && !recording.isActive
                              ? _onVideoPressed
                              : null,
                          color: c.textPrimary.withValues(alpha: 0.5),
                          disabledColor: c.textPrimary.withValues(alpha: 0.2),
                          icon: const Icon(PhosphorIconsRegular.videoCamera, size: 22),
                        ),
                      ),
                    if (widget.onSendKlipy != null)
                      SizedBox.square(
                        dimension: 48,
                        child: IconButton(
                          tooltip: 'Send a GIF or sticker',
                          onPressed: widget.isJoined && !_isUploading && !recording.isActive
                              ? _onGifPressed
                              : null,
                          color: c.textPrimary.withValues(alpha: 0.5),
                          disabledColor: c.textPrimary.withValues(alpha: 0.2),
                          icon: const Icon(PhosphorIconsRegular.gif, size: 24),
                        ),
                      ),
                    Expanded(
                      child: TextField(
                        controller: _text,
                        focusNode: _focus,
                        minLines: 1,
                        maxLines: 5,
                        maxLength: chatMessageMaxLength,
                        // The count shows below the box instead, as in RN.
                        buildCounter: (
                          _, {
                          required currentLength,
                          required isFocused,
                          maxLength,
                        }) => null,
                        // Typing mid-take would swap the stop button for send.
                        readOnly: recording.isActive || _isUploading,
                        textCapitalization: TextCapitalization.sentences,
                        style: t.bodyLarge?.copyWith(fontSize: ChummeType.subtitle),
                        decoration: InputDecoration(
                          hintText: widget.isJoined ? widget.hintText : 'Joining room...',
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        ),
                      ),
                    ),
                    SizedBox.square(
                      dimension: 48,
                      child: _isUploading
                          ? Semantics(
                              label: _uploadingVideo
                                  ? 'Sending video message'
                                  : 'Sending voice message',
                              child: Center(
                                child: SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: c.brandPrimary,
                                  ),
                                ),
                              ),
                            )
                          : hasText
                          ? IconButton(
                              tooltip: 'Send message',
                              onPressed: canSend ? _send : null,
                              color: c.brandPrimary,
                              disabledColor: c.textPrimary.withValues(alpha: 0.2),
                              icon: const Icon(PhosphorIconsFill.paperPlaneRight, size: 20),
                            )
                          : IconButton(
                              tooltip: recording.isActive
                                  ? 'Stop recording'
                                  : 'Record voice message',
                              // A take must stay stoppable even if the socket drops
                              // mid-take, or it is stranded with no way out.
                              onPressed: recording.isActive || canRecord ? _onMicPressed : null,
                              color: recording.isActive
                                  ? c.brandPrimary
                                  : c.textPrimary.withValues(alpha: 0.5),
                              disabledColor: c.textPrimary.withValues(alpha: 0.2),
                              icon: Icon(
                                recording.isActive
                                    ? PhosphorIconsFill.stopCircle
                                    : PhosphorIconsRegular.microphone,
                                size: 22,
                              ),
                            ),
                    ),
                  ],
                ),
              ),
              if (hasText)
                Padding(
                  padding: const EdgeInsets.only(top: ChummeSpace.s1, left: 14),
                  child: Text(
                    '${value.text.length}/$chatMessageMaxLength',
                    style: caption?.copyWith(fontSize: ChummeType.caption),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Asks the admin whether a clip over the limit may go out as its first 30
/// seconds (the server does the cut). True to send it.
Future<bool> confirmVideoTrim(BuildContext context, Duration length) {
  final limit = communityAdminVideoMaxDuration.inSeconds;
  // Rounded up: a 30.4 s clip is over a 30 s limit, so it mustn't read "0:30".
  final seconds = (length.inMilliseconds / 1000).ceil();
  final shown = '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  return showChummeConfirm(
    context,
    title: 'Send the first $limit seconds?',
    message:
        'This video is $shown long. Videos in a Circle can be up to $limit seconds, '
        'so only its first $limit seconds will be sent.',
    confirmLabel: 'Send',
  );
}

/// The status line while a take runs.
class _RecordingBar extends StatelessWidget {
  const _RecordingBar({required this.remaining});

  final Duration remaining;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final seconds = (remaining.inMilliseconds / 1000).ceil();
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: ChummeSpace.s2),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: ChummeSpace.s2,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(color: c.brandPrimary, shape: BoxShape.circle),
              child: const SizedBox.square(dimension: 8),
            ),
            Text(
              'Recording... ${seconds}s',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: c.textPrimary.withValues(alpha: 0.6)),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Replying to …" above the box, with a way out.
class _ReplyPreview extends StatelessWidget {
  const _ReplyPreview({required this.message, this.onCancel});

  final RoomMessage message;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final name = message.author?.displayName ?? 'message';
    return Container(
      margin: const EdgeInsets.only(bottom: ChummeSpace.s2),
      padding: const EdgeInsets.only(left: 10, top: 10, bottom: 10),
      decoration: BoxDecoration(
        color: c.textPrimary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: ChummeSpace.s2,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: c.brandPrimary,
                borderRadius: BorderRadius.circular(2),
              ),
              child: const SizedBox(width: 3),
            ),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Replying to $name',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.labelSmall?.copyWith(letterSpacing: 0, color: c.brandPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      message.preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.bodySmall?.copyWith(fontSize: ChummeType.bodySm, color: c.textMuted),
                    ),
                  ],
                ),
              ),
            ),
            Center(
              child: IconButton(
                tooltip: 'Cancel reply',
                onPressed: onCancel,
                color: c.textPrimary.withValues(alpha: 0.4),
                icon: const Icon(PhosphorIconsBold.x, size: 18),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
