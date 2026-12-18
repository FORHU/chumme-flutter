import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/toast.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/room_message.dart';
import '../providers/pinned_messages.dart';
import 'chat_message_bubble.dart';
import 'message_actions.dart';
import 'message_jump_controller.dart';

/// The message list, newest at the bottom. Port of RN `ChatMessageList.tsx`.
/// The room's pinned banner is the screen's, above the tabs.
///
/// A new message scrolls into view if it's yours or you're already at the
/// bottom. Otherwise it counts towards the "N new messages" jump bar.
///
/// Long-pressing a message opens its options (reply, pin, and on someone
/// else's: view profile, report; on your own: delete). Tapping a quote or a
/// pin scrolls to that message and flashes it.
class ChatMessageList extends StatefulWidget {
  const ChatMessageList({
    super.key,
    required this.messages,
    required this.currentUserId,
    this.onReply,
    this.onOpenThread,
    this.pinned = const [],
    this.onPin,
    this.onUnpin,
    this.jump,
    this.onViewProfile,
    this.onReport,
    this.onDelete,
    this.onToggleReaction,
    this.onRemoveFailed,
  });

  /// Oldest first.
  final List<RoomMessage> messages;
  final String currentUserId;
  final ValueChanged<RoomMessage>? onReply;
  final ValueChanged<RoomMessage>? onOpenThread;

  /// The room's pins, newest first, to mark pinned bubbles. Pinning is
  /// offered only when [onPin] and [onUnpin] are both passed, which the
  /// screen does for Community Admins.
  final List<RoomMessage> pinned;
  final ValueChanged<RoomMessage>? onPin;
  final ValueChanged<String>? onUnpin;

  /// Scroll requests from outside the list, such as the pinned banner.
  final MessageJumpController? jump;

  /// The sender of someone else's message: tapping their photo or name, or
  /// "View profile" in the menu.
  final ValueChanged<MessageAuthor>? onViewProfile;

  /// "Report" on someone else's message.
  final ValueChanged<RoomMessage>? onReport;

  /// "Delete" on your own message. The list asks for confirmation first.
  final Future<void> Function(RoomMessage)? onDelete;

  /// Adding or removing your emoji on a message, from the menu's quick
  /// reactions or a chip under the bubble. Null hides reacting.
  final void Function(RoomMessage message, String emoji)? onToggleReaction;

  /// "Remove" on your message the server refused, with its id.
  final ValueChanged<String>? onRemoveFailed;

  @override
  State<ChatMessageList> createState() => _ChatMessageListState();
}

class _ChatMessageListState extends State<ChatMessageList> {
  // Reversed, so offset 0 is the bottom (the newest message).
  final _scroll = ScrollController();

  /// More than 100px above the bottom, as RN.
  bool _scrolledUp = false;
  int _unread = 0;

  /// So a jump can find a row's context. Rows are built lazily; see
  /// [_scrollToMessage].
  final _keys = <String, GlobalKey>{};
  String? _highlightedId;
  Timer? _highlightTimer;

  /// The messages that just came in at the bottom.
  Set<String> _arrived = const {};

  bool get _canPin => widget.onPin != null && widget.onUnpin != null;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    widget.jump?.addListener(_onJumpRequest);
  }

  @override
  void dispose() {
    widget.jump?.removeListener(_onJumpRequest);
    _highlightTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _onJumpRequest() {
    // After the frame: the list may have only just come into view.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final id = widget.jump?.take();
      if (mounted && id != null) _scrollToMessage(id);
    });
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
    if (old.jump != widget.jump) {
      old.jump?.removeListener(_onJumpRequest);
      widget.jump?.addListener(_onJumpRequest);
    }
    final messages = widget.messages;
    // Only a new message at the bottom counts: not an optimistic bubble being
    // swapped for its echo, nor history arriving above.
    if (messages.isEmpty || messages.last.id == old.messages.lastOrNull?.id) return;
    if (messages.length <= old.messages.length) return;

    // These slide in (see [ChummeAppear]); everything else holds still.
    final before = old.messages.lastOrNull?.id;
    final from = messages.lastIndexWhere((m) => m.id == before) + 1;
    _arrived = {for (final m in messages.skip(from)) m.id};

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

  /// Scrolls [id] to the middle of the list and flashes it.
  ///
  /// A far-off row isn't built, so it has no context to scroll to. Jump to
  /// where it should be by the average row height until it is, then let
  /// [Scrollable.ensureVisible] place it exactly.
  Future<void> _scrollToMessage(String id) async {
    final messages = widget.messages;
    final index = messages.indexWhere((m) => m.id == id);
    if (index == -1) {
      showChummeToast(context, 'That message is too far back to show here.');
      return;
    }
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final fromBottom = messages.length - 1 - index;
    for (var tries = 0; tries < 5 && _keys[id]?.currentContext == null; tries++) {
      if (!_scroll.hasClients) return;
      final p = _scroll.position;
      final average = (p.maxScrollExtent + p.viewportDimension) / messages.length;
      final target = fromBottom * average - p.viewportDimension / 2;
      _scroll.jumpTo(target.clamp(0.0, p.maxScrollExtent));
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    final row = _keys[id]?.currentContext;
    if (row == null || !row.mounted) return;
    await Scrollable.ensureVisible(
      row,
      alignment: 0.5,
      duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
    if (!mounted) return;
    setState(() => _highlightedId = id);
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(milliseconds: 800), () {
      if (mounted) setState(() => _highlightedId = null);
    });
  }

  Future<void> _showActions(RoomMessage message) async {
    final isPinned = widget.pinned.any((p) => p.id == message.id);
    final author = message.author;
    final isOwn = message.isFrom(widget.currentUserId);
    final action = await showMessageActions(
      context,
      message: message,
      canPin: _canPin,
      isPinned: isPinned,
      canViewProfile: !isOwn && widget.onViewProfile != null && _hasProfile(author),
      canReport: !isOwn && widget.onReport != null,
      canDelete: isOwn && !message.isLocal && widget.onDelete != null,
      onReact: widget.onToggleReaction == null
          ? null
          : (emoji) => widget.onToggleReaction!(message, emoji),
      myReactions: {
        for (final r in message.reactions)
          if (r.by(widget.currentUserId)) r.emoji,
      },
    );
    if (!mounted) return;
    switch (action) {
      case MessageAction.reply:
        widget.onReply?.call(message);
      case MessageAction.pin:
        if (widget.pinned.length >= maxPinnedMessages) return showPinLimitReached(context);
        widget.onPin?.call(message);
      case MessageAction.unpin:
        widget.onUnpin?.call(message.id);
      case MessageAction.viewProfile:
        widget.onViewProfile?.call(author!);
      case MessageAction.report:
        widget.onReport?.call(message);
      case MessageAction.delete:
        await _confirmDelete(message);
      case null:
        break;
    }
  }

  Future<void> _confirmDelete(RoomMessage message) async {
    if (!await confirmDeleteMessage(context) || !mounted) return;
    await widget.onDelete?.call(message);
  }

  static bool _hasProfile(MessageAuthor? author) => author != null && author.id.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final messages = widget.messages;
    final pinnedIds = {for (final p in widget.pinned) p.id};
    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              ListView.builder(
                controller: _scroll,
                reverse: true,
                padding: const EdgeInsets.fromLTRB(
                  ChummeSpace.s2,
                  ChummeSpace.s3,
                  ChummeSpace.s2,
                  16,
                ),
                itemCount: messages.length,
                itemBuilder: (context, i) {
                  final message = messages[messages.length - 1 - i];
                  final previous = i + 1 < messages.length
                      ? messages[messages.length - 2 - i]
                      : null;
                  return ChummeAppear(
                    key: ValueKey(message.id),
                    id: message.id,
                    arriving: _arrived.contains(message.id),
                    child: ChatMessageBubble(
                      key: _keys.putIfAbsent(message.id, GlobalKey.new),
                      message: message,
                      isOwn: message.isFrom(widget.currentUserId),
                      startsRun: !message.continues(previous),
                      onLongPress: _showActions,
                      onPressAuthor: widget.onViewProfile != null && _hasProfile(message.author)
                          ? widget.onViewProfile
                          : null,
                      onPressQuote: _scrollToMessage,
                      onOpenThread: widget.onOpenThread,
                      highlighted: message.id == _highlightedId,
                      isPinned: pinnedIds.contains(message.id),
                      currentUserId: widget.currentUserId,
                      onToggleReaction: widget.onToggleReaction,
                      onRemoveFailed: widget.onRemoveFailed,
                    ),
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
    final light = Theme.brightnessOf(context) == Brightness.light;
    final fg = hasUnread ? c.textOnBrand : c.textPrimary.withValues(alpha: 0.75);

    return Material(
      // Muted when nothing is new: having scrolled up isn't an alert.
      color: hasUnread
          ? c.brandPrimary
          : (light ? c.surfaceCard : ChummePalette.mauve800.withValues(alpha: 0.96)),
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
                            style: t.labelMedium?.copyWith(fontSize: ChummeType.bodySm, color: fg),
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
