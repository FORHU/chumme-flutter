import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/api/error_message.dart';
import '../../../core/api/json.dart';
import '../../../ds/dialogs.dart';
import '../../../ds/toast.dart';
import '../../../ds/tokens.dart';
import '../data/community_growth_repository.dart';
import '../providers/community_growth_providers.dart';
import '../providers/circles_providers.dart';
import 'community_discussion_editor.dart';
import 'community_hub_screen.dart';

class CommunityOrganizerScreen extends ConsumerStatefulWidget {
  const CommunityOrganizerScreen({super.key, required this.circleId, required this.category});
  final String circleId;
  final Json category;
  @override
  ConsumerState<CommunityOrganizerScreen> createState() => _CommunityOrganizerScreenState();
}

class _CommunityOrganizerScreenState extends ConsumerState<CommunityOrganizerScreen> {
  String _section = 'Conversations';
  Json? _metrics;
  List<Json> _rows = [];
  Object? _error;
  bool _busy = false;
  CommunityGrowthRepository get _repo => ref.read(communityGrowthRepositoryProvider);
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final section = _section;
      final rows = switch (section) {
        'Invitations' => await _repo.invites(widget.circleId),
        'Join requests' => await _repo.requests(widget.circleId),
        'Conversations' => unwrapList((await _repo.home(widget.circleId))['discussions']),
        'Events' => unwrapList((await _repo.home(widget.circleId))['events']),
        _ => <Json>[],
      };
      final metrics = section == 'Participation' ? await _repo.metrics(widget.circleId) : null;
      if (mounted) {
        setState(() {
          _rows = rows;
          _metrics = metrics;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _action(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(communityHomeProvider(widget.circleId));
      await _load();
    } catch (e) {
      if (mounted) showChummeToast(context, errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _form(
    String title,
    List<CommunityField> fields,
    Future<void> Function(Map<String, String>) submit, {
    Widget? intro,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            CommunityFormScreen(title: title, fields: fields, onSubmit: submit, intro: intro),
      ),
    );
    if (mounted) await _load();
    ref.invalidate(communityHomeProvider(widget.circleId));
    ref.invalidate(categoriesProvider);
  }

  Future<void> _setup() async {
    final category = unwrapObject((await _repo.home(widget.circleId))['category']);
    if (!mounted) return;
    await _form(
      'Welcome your community',
      [
        CommunityField(
          'source',
          'Existing community URL (optional)',
          initial: category['sourceCommunityUrl'] as String? ?? '',
        ),
        CommunityField(
          'rules',
          'Community rules',
          initial: category['rules'] as String? ?? '',
          lines: 5,
          max: 4000,
        ),
        CommunityField(
          'questions',
          'Joining questions (one per line, up to 3)',
          initial: (category['questions'] as List).join('\n'),
          lines: 4,
          max: 902,
        ),
        CommunityField(
          'approval',
          'Require owner approval',
          initial: category['requireApproval'] == true ? 'yes' : 'no',
          toggle: true,
          required: true,
        ),
      ],
      (v) async {
        final answer = v['approval']!.toLowerCase();
        if (answer != 'yes' && answer != 'no') {
          throw const FormatException('Enter yes or no for approval.');
        }
        final questions = v['questions']!
            .split('\n')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList();
        if (questions.length > 3) throw const FormatException('Use up to three questions.');
        await _repo.settings(widget.circleId, {
          'rules': v['rules'],
          'sourceCommunityUrl': v['source'],
          'questions': questions,
          'requireApproval': answer == 'yes',
        });
      },
      intro: const Text(
        'Set expectations, invite your existing members, and host a first voice conversation. Share the invitation in your existing group. Members choose to join and answer your questions.',
      ),
    );
  }

  Future<void> _invite() async {
    await _form(
      'Create invitation',
      [
        const CommunityField('label', 'Campaign name', required: true, max: 100),
        const CommunityField('days', 'Expires in days (1–90)', initial: '7', numeric: true),
        const CommunityField('limit', 'Maximum joins (optional, up to 10,000)', numeric: true),
      ],
      (v) async {
        final result = await _repo.createInvite(widget.circleId, {
          'label': v['label'],
          'expiresInDays': int.tryParse(v['days']!) ?? 7,
          if (v['limit']!.isNotEmpty) 'maxUses': int.parse(v['limit']!),
        });
        if (!mounted) return;
        await showChummeDialog<void>(
          context,
          builder: (dialog) => Padding(
            padding: const EdgeInsets.fromLTRB(
              ChummeSpace.s6,
              ChummeSpace.s6,
              ChummeSpace.s6,
              ChummeSpace.s4,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: ChummeSpace.s4,
              children: [
                Text('Invitation ready', style: Theme.of(dialog).textTheme.headlineSmall),
                SelectableText(
                  'Join ${widget.category['name']} on Chumme. Bring your voice to our next conversation!\n\n${result['shareUrl']}\n\nCopy this link now. It cannot be retrieved later.',
                  style: Theme.of(dialog).textTheme.bodyMedium,
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(
                          text:
                              'Join ${widget.category['name']} on Chumme. Bring your voice! ${result['shareUrl']}',
                        ),
                      );
                      if (dialog.mounted) Navigator.pop(dialog);
                    },
                    child: const Text('Copy invitation'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _event() async {
    await _form(
      'Schedule a voice gathering',
      [
        const CommunityField('title', 'Event name', required: true, max: 160),
        const CommunityField('agenda', 'What will you talk about?', lines: 3, max: 2000),
        const CommunityField(
          'starts',
          'Start time in the schedule’s time zone',
          dateTime: true,
          required: true,
          hint: '2026-12-12T19:00',
        ),
        const CommunityField(
          'zone',
          'Time zone',
          initial: 'Asia/Manila',
          required: true,
          hint: 'Asia/Manila or America/New_York',
        ),
        const CommunityField(
          'minutes',
          'Duration in minutes (5–180)',
          initial: '30',
          numeric: true,
        ),
        const CommunityField(
          'weekly',
          'Repeat weekly',
          toggle: true,
          initial: 'yes',
          required: true,
        ),
      ],
      (v) async {
        if (!['yes', 'no'].contains(v['weekly']!.toLowerCase())) {
          throw const FormatException('Enter yes or no for weekly recurrence.');
        }
        await _repo.createEvent(widget.circleId, {
          'title': v['title'],
          'agenda': v['agenda'],
          'startsAtLocal': v['starts'],
          'timeZone': v['zone'],
          'durationMinutes': int.tryParse(v['minutes']!) ?? 30,
          'weekly': v['weekly']!.toLowerCase() == 'yes',
        });
      },
      intro: const Text(
        'Members RSVP to each occurrence. Weekly gatherings stay at the same local time in the schedule’s time zone.',
      ),
    );
  }

  Future<void> _edit([Json? draft]) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CommunityDiscussionEditor(circleId: widget.circleId, draft: draft),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Community tools'),
      actions: [
        IconButton(
          tooltip: 'Welcome and membership settings',
          onPressed: _busy ? null : () => _action(_setup),
          icon: const Icon(Icons.settings_outlined),
        ),
      ],
    ),
    body: Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              for (final s in [
                'Conversations',
                'Invitations',
                'Join requests',
                'Events',
                'Participation',
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(s),
                    selected: s == _section,
                    onSelected: _busy
                        ? null
                        : (_) {
                            setState(() => _section = s);
                            _load();
                          },
                  ),
                ),
            ],
          ),
        ),
        if (_busy) const LinearProgressIndicator(),
        Expanded(
          child: _error != null
              ? CommunityError(error: _error!, retry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      if (_section == 'Conversations') ...[
                        FilledButton.icon(
                          onPressed: _busy ? null : () => _edit(),
                          icon: const Icon(Icons.add),
                          label: const Text('Host a clip conversation'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _action(() async {
                                  final url = await _repo.startTikTok(widget.circleId);
                                  if (!await launchUrl(
                                    Uri.parse(url),
                                    mode: LaunchMode.externalApplication,
                                  )) {
                                    throw const FormatException(
                                      'Could not open the creator connection.',
                                    );
                                  }
                                }),
                          icon: const Icon(Icons.link),
                          label: const Text('Connect your TikTok creator account'),
                        ),
                        const Text(
                          'Paste public links or connect your own creator account. Imported TikTok clips become searchable in Chumme.',
                        ),
                        for (final d in _rows)
                          Card(
                            child: ListTile(
                              title: Text(d['title'] as String),
                              subtitle: Text('${d['status']} · ${d['question']}'),
                              trailing: PopupMenuButton<String>(
                                onSelected: (action) {
                                  if (action == 'edit') {
                                    _edit(d);
                                  } else {
                                    _action(
                                      () => action == 'publish'
                                          ? _repo.publish(widget.circleId, d['id'] as String)
                                          : _repo.archive(widget.circleId, d['id'] as String),
                                    );
                                  }
                                },
                                itemBuilder: (_) => [
                                  if (d['status'] == 'DRAFT') ...[
                                    const PopupMenuItem(value: 'edit', child: Text('Edit draft')),
                                    const PopupMenuItem(
                                      value: 'publish',
                                      child: Text('Publish with host introduction'),
                                    ),
                                  ],
                                  if (d['status'] != 'ARCHIVED')
                                    const PopupMenuItem(value: 'archive', child: Text('Archive')),
                                ],
                              ),
                            ),
                          ),
                      ],
                      if (_section == 'Invitations') ...[
                        FilledButton.icon(
                          onPressed: _busy ? null : _invite,
                          icon: const Icon(Icons.add_link),
                          label: const Text('Create tracked invitation'),
                        ),
                        const Text(
                          'Each signed-in person counts once as an open. A completed, approved join counts as a use.',
                        ),
                        for (final invite in _rows)
                          Card(
                            child: ListTile(
                              title: Text(invite['label'] as String),
                              subtitle: Text(
                                '${invite['opens'] ?? 0} opens · ${invite['uses']} joins\nExpires ${communityDate(invite['expiresAt'])}${invite['revokedAt'] != null ? '\nRevoked' : ''}',
                              ),
                              trailing: invite['revokedAt'] != null
                                  ? null
                                  : IconButton(
                                      tooltip: 'Revoke invitation',
                                      icon: const Icon(Icons.link_off),
                                      onPressed: _busy
                                          ? null
                                          : () => _action(
                                              () => _repo.revokeInvite(
                                                widget.circleId,
                                                invite['id'] as String,
                                              ),
                                            ),
                                    ),
                            ),
                          ),
                      ],
                      if (_section == 'Join requests') ...[
                        if (_rows.isEmpty) const Text('No requests waiting for review.'),
                        for (final r in _rows)
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    r['user']?['name']?.toString() ??
                                        r['user']?['username']?.toString() ??
                                        'Member',
                                    style: Theme.of(context).textTheme.titleMedium,
                                  ),
                                  for (final answer in r['answers'] as List? ?? [])
                                    Padding(
                                      padding: const EdgeInsets.only(top: 8),
                                      child: Text(
                                        answer is Map
                                            ? '${answer['question']}\n${answer['answer']}'
                                            : answer.toString(),
                                      ),
                                    ),
                                  Row(
                                    children: [
                                      TextButton(
                                        onPressed: _busy
                                            ? null
                                            : () => _action(
                                                () => _repo.review(
                                                  widget.circleId,
                                                  r['id'] as String,
                                                  false,
                                                ),
                                              ),
                                        child: const Text('Decline'),
                                      ),
                                      FilledButton(
                                        onPressed: _busy
                                            ? null
                                            : () => _action(
                                                () => _repo.review(
                                                  widget.circleId,
                                                  r['id'] as String,
                                                  true,
                                                ),
                                              ),
                                        child: const Text('Approve'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                      if (_section == 'Events') ...[
                        FilledButton.icon(
                          onPressed: _busy ? null : _event,
                          icon: const Icon(Icons.event),
                          label: const Text('Schedule gathering'),
                        ),
                        for (final event in _rows)
                          Card(
                            child: ListTile(
                              title: Text(event['title'] as String),
                              subtitle: Text(
                                '${communityDate(event['nextStartsAt'])}\n${event['going']} going${event['weekly'] == true ? ' · Repeats weekly' : ''}',
                              ),
                              trailing: TextButton(
                                onPressed: _busy
                                    ? null
                                    : () => _action(
                                        () => _repo.cancelEvent(
                                          widget.circleId,
                                          event['id'] as String,
                                        ),
                                      ),
                                child: const Text('Cancel'),
                              ),
                            ),
                          ),
                      ],
                      if (_section == 'Participation' && _metrics != null) ...[
                        Text('Last 7 days', style: Theme.of(context).textTheme.headlineSmall),
                        const Text(
                          'Owner introductions and seeded accounts are excluded. Marked AI voices are counted separately. Returning contributors also spoke during the preceding 7 days.',
                        ),
                        for (final metric in <String, String>{
                          'contributors': 'Member voice contributors',
                          'voiceMessages': 'Member voice messages',
                          'voiceReplies': 'Member voice replies',
                          'aiVoiceMessages': 'Labeled AI voice messages',
                          'newMembers': 'New members',
                          'returningContributors': 'Returning contributors',
                          'retentionPercent': 'Contributor retention (%)',
                          'inviteOpens': 'Invitation opens',
                          'inviteConversions': 'Joined from these opens',
                          'inviteConversionPercent': 'Invitation conversion (%)',
                          'pendingRequests': 'Pending requests',
                        }.entries)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(metric.value),
                            trailing: Text(
                              '${_metrics![metric.key] ?? '—'}',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                        const Text('A dash means there is no comparison baseline yet.'),
                      ],
                    ],
                  ),
                ),
        ),
      ],
    ),
  );
}

class CommunityField {
  const CommunityField(
    this.key,
    this.label, {
    this.initial = '',
    this.required = false,
    this.lines = 1,
    this.max = 2048,
    this.numeric = false,
    this.toggle = false,
    this.dateTime = false,
    this.hint,
  });
  final String key, label, initial;
  final bool required, numeric, toggle, dateTime;
  final int lines, max;
  final String? hint;
}

class CommunityFormScreen extends StatefulWidget {
  const CommunityFormScreen({
    super.key,
    required this.title,
    required this.fields,
    required this.onSubmit,
    this.intro,
  });
  final String title;
  final List<CommunityField> fields;
  final Future<void> Function(Map<String, String>) onSubmit;
  final Widget? intro;
  @override
  State<CommunityFormScreen> createState() => _CommunityFormScreenState();
}

class _CommunityFormScreenState extends State<CommunityFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _controllers = {
    for (final f in widget.fields) f.key: TextEditingController(text: f.initial),
  };
  bool _busy = false;
  String? _error;
  Future<void> _pickTime(CommunityField field) async {
    final initial =
        DateTime.tryParse(_controllers[field.key]!.text) ??
        DateTime.now().add(const Duration(days: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 1825)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return;
    _controllers[field.key]!.text = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    ).toIso8601String().substring(0, 16);
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit({for (final e in _controllers.entries) e.key: e.value.text.trim()});
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = e is FormatException ? e.message : errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            ?widget.intro,
            for (final f in widget.fields)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: f.toggle
                    ? SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(f.label),
                        value: _controllers[f.key]!.text == 'yes',
                        onChanged: _busy
                            ? null
                            : (value) =>
                                  setState(() => _controllers[f.key]!.text = value ? 'yes' : 'no'),
                      )
                    : TextFormField(
                        controller: _controllers[f.key],
                        enabled: !_busy,
                        readOnly: f.dateTime,
                        onTap: f.dateTime ? () => _pickTime(f) : null,
                        minLines: f.lines,
                        maxLines: f.lines,
                        maxLength: f.max,
                        keyboardType: f.numeric ? TextInputType.number : null,
                        decoration: InputDecoration(labelText: f.label, hintText: f.hint),
                        validator: (v) => f.required && (v == null || v.trim().isEmpty)
                            ? 'Please complete this field'
                            : null,
                      ),
              ),
            if (_error != null)
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            const SizedBox(height: 20),
            FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving…' : 'Save')),
          ],
        ),
      ),
    ),
  );
}
