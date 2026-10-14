import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../data/room_message.dart';
import 'chat_message_bubble.dart';

/// The message list, newest at the bottom. Port of RN `ChatMessageList.tsx`.
///
/// A new message scrolls into view if it's yours or you're already at the
/// bottom. Otherwise it counts towards the "N new messages" jump bar.
class ChatMessageList extends StatefulWidget {
  const ChatMessageList({super.key, required this.messages, required this.currentUserId});

  /// Oldest first.
  final List<RoomMessage> messages;
  final String currentUserId;

  @override
  State<ChatMessageList> createState() => _ChatMessageListState();
}

class _ChatMessageListState extends State<ChatMessageList> {
  // Reversed, so offset 0 is the bottom (the newest message).
  final _scroll = ScrollController();

  /// More than 100px above the bottom, as RN.
  bool _scrolledUp = false;
  int _unread = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    final up = _scroll.offset > 100;
    if (up == _scrolledUp) return;
    setState(() {
      _scrolledUp = up;
      if (!up) _unread = 0;
    });
  }

  @override
  void didUpdateWidget(ChatMessageList old) {
    super.didUpdateWidget(old);
    final messages = widget.messages;
    // Only a new message at the bottom counts: not an optimistic bubble being
    // swapped for its echo, nor history arriving above.
    if (messages.isEmpty || messages.last.id == old.messages.lastOrNull?.id) return;
    if (messages.length <= old.messages.length) return;

    if (messages.last.isFrom(widget.currentUserId) || !_scrolledUp) {
      _unread = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToPresent());
    } else {
      _unread++;
    }
  }

  void _jumpToPresent() {
    if (!mounted) return;
    if (_scroll.hasClients) {
      _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
    setState(() => _unread = 0);
  }

  @override
  Widget build(BuildContext context) {
    final messages = widget.messages;
    return Stack(
      children: [
        ListView.builder(
          controller: _scroll,
          reverse: true,
          padding: const EdgeInsets.fromLTRB(ChummeSpace.s2, ChummeSpace.s3, ChummeSpace.s2, 16),
          itemCount: messages.length,
          itemBuilder: (context, i) {
            final message = messages[messages.length - 1 - i];
            return ChatMessageBubble(
              key: ValueKey(message.id),
              message: message,
              isOwn: message.isFrom(widget.currentUserId),
            );
          },
        ),
        if (_scrolledUp || _unread > 0)
          Positioned(
            left: 10,
            right: 10,
            bottom: ChummeSpace.s2,
            child: _JumpBar(
              unread: _unread,
              onJump: _jumpToPresent,
              onMarkRead: () => setState(() => _unread = 0),
            ),
          ),
      ],
    );
  }
}

/// Says how far behind you are, and doubles as "jump to present" when nothing
/// new is waiting (RN's Discord-style bar).
class _JumpBar extends StatelessWidget {
  const _JumpBar({required this.unread, required this.onJump, required this.onMarkRead});

  final int unread;
  final VoidCallback onJump;
  final VoidCallback onMarkRead;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final hasUnread = unread > 0;
    final plural = unread == 1 ? '' : 's';
    final label = hasUnread
        ? '${unread > 99 ? '99+' : unread} new message$plural'
        : 'Jump to present';
    final fg = hasUnread ? c.textPrimary : c.textPrimary.withValues(alpha: 0.75);

    return Material(
      // Muted when nothing is new: having scrolled up isn't an alert.
      color: hasUnread ? c.brandPrimary : ChummePalette.mauve800.withValues(alpha: 0.96),
      borderRadius: BorderRadius.circular(ChummeRadius.sm),
      elevation: 5,
      child: SizedBox(
        height: 34,
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: onJump,
                borderRadius: BorderRadius.circular(ChummeRadius.sm),
                child: Semantics(
                  button: true,
                  label: hasUnread ? '$label, jump to present' : label,
                  excludeSemantics: true,
                  child: Padding(
                    padding: const EdgeInsets.only(left: ChummeSpace.s3),
                    child: Row(
                      spacing: 7,
                      children: [
                        Icon(PhosphorIconsBold.arrowDown, size: 14, color: fg),
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.labelMedium?.copyWith(fontSize: 12.5, color: fg),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (hasUnread)
              // Dismisses the bar without moving: you stay where you are.
              InkWell(
                onTap: onMarkRead,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    spacing: 5,
                    children: [
                      Text('Mark As Read', style: t.labelSmall?.copyWith(letterSpacing: 0)),
                      Icon(PhosphorIconsBold.checks, size: 13, color: c.textPrimary),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
