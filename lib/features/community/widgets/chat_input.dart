import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/network/connectivity.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';

/// RN `INPUT_LIMITS.chatMessage.max`.
const chatMessageMaxLength = 2000;

/// Text composer. Port of RN `modules/community/components/ChatInput.tsx`
/// without voice recording or the reply preview (separate tasks).
///
/// Sending is refused while the room isn't joined, and the text stays in the
/// box to send once the room is back.
class ChatInput extends ConsumerStatefulWidget {
  const ChatInput({
    super.key,
    required this.isJoined,
    required this.onSend,
    this.isConnected = false,
    this.joinError,
  });

  final bool isJoined;

  /// With [joinError], picks what the not-joined notice says.
  final bool isConnected;
  final String? joinError;

  /// Returns whether the message went out. The box clears only if it did.
  final bool Function(String text) onSend;

  @override
  ConsumerState<ChatInput> createState() => _ChatInputState();
}

class _ChatInputState extends ConsumerState<ChatInput> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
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

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final isOnline = ref.watch(isOnlineProvider).value ?? true;
    final caption = t.bodySmall?.copyWith(color: c.textPrimary.withValues(alpha: 0.6));

    return Padding(
      padding: const EdgeInsets.all(ChummeSpace.s4),
      child: ValueListenableBuilder(
        valueListenable: _text,
        builder: (context, value, _) {
          final hasText = value.text.trim().isNotEmpty;
          final canSend = widget.isJoined && hasText;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!widget.isJoined)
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
                  color: ChummePalette.grey920,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: c.hairlineLight),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _text,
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
                        textCapitalization: TextCapitalization.sentences,
                        style: t.bodyLarge?.copyWith(fontSize: 16),
                        decoration: InputDecoration(
                          hintText: widget.isJoined ? 'Message...' : 'Joining room...',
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
                      child: IconButton(
                        tooltip: 'Send message',
                        onPressed: canSend ? _send : null,
                        color: c.brandPrimary,
                        disabledColor: c.textPrimary.withValues(alpha: 0.2),
                        icon: const Icon(PhosphorIconsFill.paperPlaneRight, size: 20),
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
                    style: caption?.copyWith(fontSize: 11),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
