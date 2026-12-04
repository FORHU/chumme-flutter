import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/error_message.dart';
import '../../../core/api/json.dart';
import '../../../core/files/file_upload_repository.dart';
import '../data/community_growth_repository.dart';
import '../providers/community_growth_providers.dart';
import '../providers/voice_recording.dart';
import '../widgets/synthetic_voice_sheet.dart';

class CommunityDiscussionEditor extends ConsumerStatefulWidget {
  const CommunityDiscussionEditor({super.key, required this.circleId, this.draft});
  final String circleId;
  final Json? draft;
  @override
  ConsumerState<CommunityDiscussionEditor> createState() => _CommunityDiscussionEditorState();
}

class _CommunityDiscussionEditorState extends ConsumerState<CommunityDiscussionEditor> {
  final _form = GlobalKey<FormState>();
  late final _url = TextEditingController(text: widget.draft?['sourceUrl'] as String?);
  late final _title = TextEditingController(text: widget.draft?['title'] as String?);
  late final _question = TextEditingController(text: widget.draft?['question'] as String?);
  late final _goal = TextEditingController(text: '${widget.draft?['participationGoal'] ?? 10}');
  final _search = TextEditingController();
  late String? _introId = widget.draft?['hostIntroFileId'] as String?;
  late String? _draftId = widget.draft?['id'] as String?;
  double? _introDuration;
  String _platform = 'YOUTUBE';
  List<Json> _clips = [];
  String? _error;
  bool _busy = false, _recording = false;
  String? _nextTikTokPage;
  bool _synced = false;
  CommunityGrowthRepository get _repo => ref.read(communityGrowthRepositoryProvider);
  @override
  void dispose() {
    for (final c in [_url, _title, _question, _goal, _search]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } catch (e) {
      if (mounted) setState(() => _error = e is FormatException ? e.message : errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _select(Json clip) {
    final id = clip['id'] ?? clip['videoId'];
    _url.text =
        (clip['url'] ??
                clip['externalUrl'] ??
                (_platform == 'YOUTUBE' ? 'https://www.youtube.com/watch?v=$id' : ''))
            .toString();
    if (clip['title'] is String) _title.text = clip['title'] as String;
    setState(() => _clips = []);
  }

  Future<void> _attach(VoiceTake take) async {
    if (mounted) setState(() => _recording = false);
    await _run(() async {
      try {
        final upload = await ref
            .read(fileUploadRepositoryProvider)
            .upload(
              File(take.path),
              category: 'recordings',
              contentType: 'audio/mp4',
              filename: 'host-introduction.m4a',
            );
        if (mounted) {
          setState(() {
            _introId = upload.id;
            _introDuration = take.duration.toDouble();
          });
        }
      } finally {
        take.discard();
      }
    });
  }

  Future<void> _record() async {
    final recorder = ref.read(voiceRecordingProvider.notifier);
    if (_recording) {
      final take = await recorder.finish();
      if (mounted) setState(() => _recording = false);
      if (take != null) await _attach(take);
    } else {
      final started = await recorder.start(
        maxDuration: const Duration(seconds: 30),
        onAutoStop: _attach,
      );
      if (mounted) {
        setState(() {
          _recording = started;
          if (!started) _error = 'Microphone access is needed to record an introduction.';
        });
      }
    }
  }

  Future<void> _save(bool publish) async {
    if (!_form.currentState!.validate()) return;
    if (publish && _introId == null) {
      setState(() => _error = 'Attach a host voice introduction before publishing.');
      return;
    }
    await _run(() async {
      final saved = await _repo.saveDiscussion(widget.circleId, {
        'sourceUrl': _url.text.trim(),
        'title': _title.text.trim(),
        'question': _question.text.trim(),
        'participationGoal': int.parse(_goal.text),
        'hostIntroFileId': ?_introId,
        'hostIntroDuration': ?_introDuration,
      }, discussionId: _draftId);
      _draftId = saved['id'] as String;
      if (publish) await _repo.publish(widget.circleId, saved['id'] as String);
      ref.invalidate(communityHomeProvider(widget.circleId));
      if (mounted) Navigator.pop(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(voiceRecordingProvider);
    return PopScope(
      canPop: !_busy && !_recording,
      child: Scaffold(
        appBar: AppBar(title: const Text('Host a conversation')),
        body: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                'Give people a reason to speak',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const Text(
                'Choose a clip, ask one clear question, and introduce the conversation in your own voice or a labeled AI voice.',
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _url,
                enabled: !_busy && !_recording,
                decoration: const InputDecoration(labelText: 'YouTube or full TikTok video URL'),
                maxLength: 2048,
                validator: (v) =>
                    v == null || !v.startsWith('https://') ? 'Paste an HTTPS video link' : null,
              ),
              OutlinedButton(
                onPressed: _busy || _recording
                    ? null
                    : () => _run(() async {
                        final clip = await _repo.importClip(_url.text.trim());
                        if (mounted) {
                          if (_title.text.isEmpty && clip['title'] is String) {
                            _title.text = clip['title'] as String;
                          }
                          setState(() {});
                        }
                      }),
                child: const Text('Check and import link'),
              ),
              ExpansionTile(
                title: const Text('Find a clip'),
                children: [
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'YOUTUBE', label: Text('YouTube')),
                      ButtonSegment(value: 'TIKTOK', label: Text('TikTok catalog')),
                    ],
                    selected: {_platform},
                    onSelectionChanged: _busy
                        ? null
                        : (v) => setState(() {
                            _platform = v.first;
                            _clips = [];
                          }),
                  ),
                  TextField(
                    controller: _search,
                    decoration: const InputDecoration(labelText: 'Search topics'),
                    maxLength: 100,
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                            final clips = await _repo.searchClips(_search.text.trim(), _platform);
                            if (mounted) setState(() => _clips = clips);
                          }),
                    child: const Text('Search'),
                  ),
                  if (_platform == 'TIKTOK') ...[
                    const Text(
                      'Search covers imported clips. Sync videos from your connected creator account to add more.',
                    ),
                    TextButton(
                      onPressed: _busy || (_synced && _nextTikTokPage == null)
                          ? null
                          : () => _run(() async {
                              final page = await _repo.syncTikTok(pageToken: _nextTikTokPage);
                              if (mounted) {
                                setState(() {
                                  _clips = [..._clips, ...unwrapList(page['items'])];
                                  _nextTikTokPage = page['nextPageToken']?.toString();
                                  _synced = true;
                                });
                              }
                            }),
                      child: Text(
                        _synced && _nextTikTokPage != null
                            ? 'Load more creator videos'
                            : _synced
                            ? 'Creator videos synced'
                            : 'Sync my creator videos',
                      ),
                    ),
                  ],
                  for (final clip in _clips)
                    ListTile(
                      title: Text(clip['title']?.toString() ?? 'Video'),
                      subtitle: Text(
                        clip['channelTitle']?.toString() ?? clip['author']?.toString() ?? '',
                      ),
                      onTap: () => _select(clip),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _title,
                enabled: !_busy && !_recording,
                maxLength: 160,
                decoration: const InputDecoration(labelText: 'Conversation title'),
                validator: (v) => v == null || v.trim().isEmpty ? 'Add a title' : null,
              ),
              TextFormField(
                controller: _question,
                enabled: !_busy && !_recording,
                minLines: 2,
                maxLines: 4,
                maxLength: 1000,
                decoration: const InputDecoration(
                  labelText: 'What would you like members to answer?',
                ),
                validator: (v) =>
                    v == null || v.trim().length < 5 ? 'Ask a discussion question' : null,
              ),
              TextFormField(
                controller: _goal,
                enabled: !_busy && !_recording,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Goal: distinct member voices'),
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  return n == null || n < 1 || n > 10000 ? 'Choose 1–10,000' : null;
                },
              ),
              const SizedBox(height: 20),
              Text(
                _introId == null
                    ? 'Host voice introduction (up to 30 seconds)'
                    : 'Host introduction attached',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _record,
                icon: Icon(_recording ? Icons.stop : Icons.mic_none),
                label: Text(_recording ? 'Stop and attach recording' : 'Record introduction'),
              ),
              TextButton.icon(
                onPressed: _busy || _recording
                    ? null
                    : () => showSyntheticVoiceSheet(
                        context,
                        maxSeconds: 30,
                        postLabel: 'Attach introduction',
                        onPost: (comment) async {
                          setState(() {
                            _introId = comment.fileId;
                            _introDuration = comment.duration;
                          });
                          return null;
                        },
                      ),
                icon: const Icon(Icons.auto_awesome),
                label: const Text('Create a labeled AI introduction'),
              ),
              if (_error != null)
                Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy || _recording ? null : () => _save(true),
                child: Text(_busy ? 'Saving…' : 'Publish conversation'),
              ),
              TextButton(
                onPressed: _busy || _recording ? null : () => _save(false),
                child: const Text('Save draft'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
