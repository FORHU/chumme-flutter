import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/api/error_message.dart';
import '../../../core/api/json.dart';
import '../../../ds/toast.dart';
import '../data/community_growth_repository.dart';
import '../providers/community_growth_providers.dart';
import '../providers/circles_providers.dart';
import 'community_organizer_screen.dart';

/// The community's conversation and event home, also reachable from its chat.
class CommunityHubScreen extends ConsumerWidget {
  const CommunityHubScreen({super.key, required this.circleId});
  final String circleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = ref.watch(communityHomeProvider(circleId));
    return Scaffold(
      appBar: AppBar(title: Text(home.value?['category']?['name']?.toString() ?? 'Community')),
      body: home.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) =>
            CommunityError(error: e, retry: () => ref.invalidate(communityHomeProvider(circleId))),
        data: (data) => RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(communityHomeProvider(circleId));
            await ref.read(communityHomeProvider(circleId).future);
          },
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (data['canManage'] == true) ...[
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.tune),
                  label: const Text('Community tools'),
                  onPressed: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => CommunityOrganizerScreen(
                          circleId: circleId,
                          category: unwrapObject(data['category']),
                        ),
                      ),
                    );
                    ref.invalidate(communityHomeProvider(circleId));
                  },
                ),
                const SizedBox(height: 16),
              ],
              if (data['canEnter'] != true)
                CommunityJoinForm(
                  circleId: circleId,
                  details: unwrapObject(data['category']),
                  requestStatus: data['requestStatus'] as String?,
                )
              else ...[
                if (data['roomId'] != null)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.forum_outlined),
                    label: const Text('Open community chat'),
                    onPressed: () => context.push(
                      Routes.chatRoomLocation(
                        roomId: data['roomId'] as String,
                        roomName: data['category']['name'] as String,
                        communityAdminId: data['category']['ownerId'] as String?,
                        circleId: circleId,
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
                Text(
                  'Start with a clip. Hear each other.',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                const Text('Watch, listen to the host, then add your voice to the question.'),
                const SizedBox(height: 16),
                if (unwrapList(data['discussions']).isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text('Your first hosted conversation will appear here.'),
                  ),
                for (final d in unwrapList(data['discussions']))
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${d['sourcePlatform']} · ${d['status']}',
                            style: Theme.of(context).textTheme.labelMedium,
                          ),
                          const SizedBox(height: 8),
                          Text(d['title'] as String, style: Theme.of(context).textTheme.titleLarge),
                          const SizedBox(height: 8),
                          Text(d['question'] as String),
                          const SizedBox(height: 12),
                          LinearProgressIndicator(
                            value:
                                ((d['voiceContributors'] as num) / (d['participationGoal'] as num))
                                    .clamp(0, 1)
                                    .toDouble(),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${d['voiceContributors']} of ${d['participationGoal']} member voices · ${d['voiceReplies']} replies',
                          ),
                          if (d['status'] == 'PUBLISHED')
                            TextButton.icon(
                              icon: const Icon(Icons.mic_none),
                              label: const Text('Join voice conversation'),
                              onPressed: () => context.push(
                                Routes.communityDiscussionLocation(circleId, d['id'] as String),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
                Text('Meet again', style: Theme.of(context).textTheme.titleLarge),
                if (unwrapList(data['events']).isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text('No upcoming community events.'),
                  ),
                for (final event in unwrapList(data['events']))
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            event['title'] as String,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            '${communityDate(event['nextStartsAt'])} · ${event['durationMinutes']} min${event['weekly'] == true ? ' · Weekly' : ''}',
                          ),
                          Text('Schedule zone: ${event['timeZone']}'),
                          if ((event['agenda'] as String).isNotEmpty)
                            Text(event['agenda'] as String),
                          Row(
                            children: [
                              Expanded(child: Text('${event['going']} going')),
                              TextButton(
                                onPressed: () async {
                                  try {
                                    await ref
                                        .read(communityGrowthRepositoryProvider)
                                        .rsvp(
                                          circleId,
                                          event['id'] as String,
                                          event['isGoing'] != true,
                                        );
                                    ref.invalidate(communityHomeProvider(circleId));
                                  } catch (e) {
                                    if (context.mounted) showChummeToast(context, errorMessage(e));
                                  }
                                },
                                child: Text(event['isGoing'] == true ? 'Cancel RSVP' : 'I’m going'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

String communityDate(Object? value) {
  final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
  if (date == null) return 'Time unavailable';
  return '${date.day}/${date.month}/${date.year} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')} (your time)';
}

class CommunityError extends StatelessWidget {
  const CommunityError({super.key, required this.error, required this.retry});
  final Object error;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(errorMessage(error)),
          TextButton(onPressed: retry, child: const Text('Try again')),
        ],
      ),
    ),
  );
}

class CommunityInviteScreen extends ConsumerWidget {
  const CommunityInviteScreen({super.key, required this.token});
  final String token;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Community invitation')),
    body: ref
        .watch(communityInviteProvider(token))
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) =>
              CommunityError(error: e, retry: () => ref.invalidate(communityInviteProvider(token))),
          data: (details) => ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(details['name'] as String, style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 16),
              CommunityJoinForm(
                circleId: details['categoryId'] as String,
                inviteToken: token,
                details: details,
              ),
            ],
          ),
        ),
  );
}

class CommunityJoinForm extends ConsumerStatefulWidget {
  const CommunityJoinForm({
    super.key,
    required this.circleId,
    required this.details,
    this.inviteToken,
    this.requestStatus,
  });
  final String circleId;
  final Json details;
  final String? inviteToken;
  final String? requestStatus;
  @override
  ConsumerState<CommunityJoinForm> createState() => _CommunityJoinFormState();
}

class _CommunityJoinFormState extends ConsumerState<CommunityJoinForm> {
  late final _answers = List.generate(
    (widget.details['questions'] as List? ?? []).length,
    (_) => TextEditingController(),
  );
  final _code = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _accepted = false, _busy = false, _pending = false;
  String? _error;
  @override
  void dispose() {
    for (final c in _answers) {
      c.dispose();
    }
    _code.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    if (!_form.currentState!.validate() || !_accepted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref.read(communityGrowthRepositoryProvider).join(widget.circleId, {
        'answers': _answers.map((c) => c.text.trim()).toList(),
        'acceptRules': true,
        'inviteToken': ?widget.inviteToken,
        if (_code.text.trim().isNotEmpty) 'accessCode': _code.text.trim(),
      });
      ref.invalidate(communityHomeProvider(widget.circleId));
      ref.invalidate(categoriesProvider);
      if (!mounted) return;
      if (result['status'] == 'PENDING') {
        setState(() => _pending = true);
      } else {
        context.pushReplacement(Routes.communityHubLocation(widget.circleId));
      }
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_pending || widget.requestStatus == 'PENDING') {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: Text(
          'Your request is waiting for the community owner. Reopen this community after approval.',
        ),
      );
    }
    final questions = widget.details['questions'] as List? ?? [];
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.requestStatus == 'REJECTED'
                ? 'Your previous request was declined. You can apply again.'
                : 'Join this voice community',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if ((widget.details['rules'] as String? ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(widget.details['rules'] as String),
            ),
          for (var i = 0; i < questions.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: TextFormField(
                controller: _answers[i],
                decoration: InputDecoration(labelText: questions[i].toString()),
                maxLength: 1000,
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Please answer this question' : null,
              ),
            ),
          if (widget.inviteToken == null && widget.details['visibility'] != 'PUBLIC')
            TextFormField(
              controller: _code,
              decoration: const InputDecoration(labelText: 'Community access code'),
              obscureText: true,
            ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _accepted,
            onChanged: _busy ? null : (v) => setState(() => _accepted = v ?? false),
            title: const Text('I agree to the community rules and respectful participation.'),
          ),
          if (_error != null)
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          FilledButton(
            onPressed: _busy || !_accepted ? null : _join,
            child: Text(
              _busy
                  ? 'Submitting…'
                  : (widget.details['requireApproval'] == true ||
                        widget.details['requiresApproval'] == true)
                  ? 'Request to join'
                  : 'Join community',
            ),
          ),
        ],
      ),
    );
  }
}
