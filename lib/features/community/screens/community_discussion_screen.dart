import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/error_message.dart';
import '../../../core/auth/auth_session.dart';
import '../../../core/files/file_upload_repository.dart';
import '../../../ds/toast.dart';
import '../../sports/widgets/match_composer.dart';
import '../data/community_growth_repository.dart';
import '../data/room_message.dart';
import '../providers/community_growth_providers.dart';
import '../widgets/chat_message_bubble.dart';
import '../widgets/synthetic_voice_sheet.dart';
import 'community_hub_screen.dart';

class CommunityDiscussionScreen extends ConsumerStatefulWidget {
  const CommunityDiscussionScreen({super.key, required this.circleId, required this.discussionId});
  final String circleId, discussionId;
  @override
  ConsumerState<CommunityDiscussionScreen> createState() => _CommunityDiscussionScreenState();
}

class _CommunityDiscussionScreenState extends ConsumerState<CommunityDiscussionScreen> {
  final List<RoomMessage> _older = [];
  String? _cursor;
  bool _loadingOlder = false, _reachedStart = false;
  ({String circleId, String discussionId}) get _key =>
      (circleId: widget.circleId, discussionId: widget.discussionId);
  void _refresh() {
    ref.invalidate(communityThreadProvider(_key));
    ref.invalidate(communityHomeProvider(widget.circleId));
  }

  Future<void> _loadOlder(String cursor) async {
    setState(() => _loadingOlder = true);
    try {
      final page = CommunityThread(
        await ref
            .read(communityGrowthRepositoryProvider)
            .thread(widget.circleId, widget.discussionId, before: cursor),
      );
      if (mounted) {
        setState(() {
          _older.insertAll(0, page.messages.where((m) => m.id != page.discussion['rootMessageId']));
          _cursor = page.nextCursor;
          _reachedStart = !page.hasMore;
        });
      }
    } catch (e) {
      if (mounted) showChummeToast(context, errorMessage(e));
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final thread = ref.watch(communityThreadProvider(_key));
    final me = ref.watch(currentUserProvider)?.id ?? '';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Voice conversation'),
        actions: [
          IconButton(
            tooltip: 'Refresh conversation',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: thread.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => CommunityError(error: e, retry: _refresh),
        data: (data) {
          final root = data.messages.where((m) => m.id == data.discussion['rootMessageId']);
          final replies = <String, RoomMessage>{
            for (final m in [
              ..._older,
              ...data.messages.where((m) => m.id != data.discussion['rootMessageId']),
            ])
              m.id: m,
          }.values.toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));
          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final m in root)
                      ChatMessageBubble(message: m, isOwn: m.author?.id == me, currentUserId: me),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Listen to the introduction. Share your take in a short voice reply. AI voices carry a visible label.',
                      ),
                    ),
                    if (!_reachedStart && data.hasMore)
                      TextButton(
                        onPressed: _loadingOlder
                            ? null
                            : () => _loadOlder(_cursor ?? data.nextCursor!),
                        child: Text(_loadingOlder ? 'Loading…' : 'Load earlier voices'),
                      ),
                    for (final m in replies)
                      ChatMessageBubble(
                        key: ValueKey(m.id),
                        message: m,
                        isOwn: m.author?.id == me,
                        currentUserId: me,
                      ),
                  ],
                ),
              ),
              TextButton.icon(
                icon: const Icon(Icons.auto_awesome),
                label: const Text('Create a labeled AI voice reply'),
                onPressed: () => showSyntheticVoiceSheet(
                  context,
                  onPost: (comment) async {
                    try {
                      await ref
                          .read(communityGrowthRepositoryProvider)
                          .reply(
                            widget.circleId,
                            widget.discussionId,
                            fileId: comment.fileId,
                            duration: comment.duration.ceil(),
                            waveform: comment.waveform,
                          );
                      _refresh();
                      return null;
                    } catch (e) {
                      return errorMessage(e);
                    }
                  },
                ),
              ),
              MatchComposer(
                accent: Theme.of(context).colorScheme.primary,
                conversationPrompt: data.discussion['question'] as String?,
                onSendVoice: (take) async {
                  try {
                    final file = await ref
                        .read(fileUploadRepositoryProvider)
                        .upload(
                          File(take.path),
                          category: 'recordings',
                          contentType: 'audio/mp4',
                          filename: 'community-voice.m4a',
                        );
                    await ref
                        .read(communityGrowthRepositoryProvider)
                        .reply(
                          widget.circleId,
                          widget.discussionId,
                          fileId: file.id,
                          duration: take.duration,
                          waveform: take.waveform,
                        );
                    take.discard();
                    _refresh();
                    return null;
                  } catch (e) {
                    return errorMessage(e);
                  }
                },
              ),
            ],
          );
        },
      ),
    );
  }
}
