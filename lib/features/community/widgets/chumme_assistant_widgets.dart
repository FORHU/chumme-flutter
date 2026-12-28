import 'package:flutter/material.dart';

import '../../../core/api/error_message.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/sheets.dart';
import '../../../ds/toast.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/chumme_assistant.dart';

/// Longest note an admin can give Chumme. Matches the API's limit.
const chummeNoteMaxLength = 300;

/// The Community Admin's settings for Chumme in their room: whether it
/// answers `@chumme`, and a note that sets its tone. [onSave] gets only what
/// changed (a cleared note as "") and throws if the server says no.
Future<void> showChummeSettingsSheet(
  BuildContext context, {
  required ChummeRoomSettings settings,
  required Future<void> Function({bool? enabled, String? note}) onSave,
}) => showChummeSheet<void>(
  context,
  builder: (_) => _ChummeSettingsSheet(settings: settings, onSave: onSave),
);

class _ChummeSettingsSheet extends StatefulWidget {
  const _ChummeSettingsSheet({required this.settings, required this.onSave});

  final ChummeRoomSettings settings;
  final Future<void> Function({bool? enabled, String? note}) onSave;

  @override
  State<_ChummeSettingsSheet> createState() => _ChummeSettingsSheetState();
}

class _ChummeSettingsSheetState extends State<_ChummeSettingsSheet> {
  late bool _enabled = widget.settings.enabled;
  late final _note = TextEditingController(text: widget.settings.note ?? '');
  bool _saving = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final note = _note.text.trim();
    final enabledChanged = _enabled != widget.settings.enabled;
    final noteChanged = note != (widget.settings.note ?? '').trim();
    if (!enabledChanged && !noteChanged) return Navigator.of(context).pop();
    setState(() => _saving = true);
    try {
      await widget.onSave(
        enabled: enabledChanged ? _enabled : null,
        note: noteChanged ? note : null,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showChummeToast(context, errorMessage(e), title: 'Not saved');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(ChummeSpace.s5, 0, ChummeSpace.s5, ChummeSpace.s5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: ChummeSpace.s3,
        children: [
          Row(
            spacing: ChummeSpace.s3,
            children: [
              const ChummeAssistantAvatar(),
              Expanded(child: Text('Chumme in this room', style: t.titleMedium)),
              const ChummeAiBadge(),
            ],
          ),
          Text(
            'Members can type @${widget.settings.username} in a comment to ask Chumme, the AI '
            'assistant. It answers under the post, for everyone to see.',
            style: t.bodyMedium?.copyWith(color: c.textSecondary),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Chumme answers here'),
            value: _enabled,
            onChanged: _saving ? null : (v) => setState(() => _enabled = v),
          ),
          TextField(
            controller: _note,
            enabled: !_saving,
            minLines: 2,
            maxLines: 4,
            maxLength: chummeNoteMaxLength,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Note for Chumme (optional)',
              hintText: 'e.g. You’re the hype-man for our fan club. Keep it upbeat.',
              alignLabelWithHint: true,
            ),
          ),
          ChummeButton(label: 'Save', loading: _saving, onPressed: _save),
        ],
      ),
    );
  }
}

/// Chumme's photo on its comments: the Chorus mark in a disc, the size of a
/// member's avatar. Chumme has no profile to open.
class ChummeAssistantAvatar extends StatelessWidget {
  const ChummeAssistantAvatar({super.key, this.size = ChummeAvatarSize.sm});

  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return Semantics(
      label: 'Chumme, AI assistant',
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: c.surfaceCardPressed,
          border: Border.all(color: c.brandPrimary.withValues(alpha: 0.6), width: 1.5),
        ),
        child: ChummeMark(size: size * 0.55),
      ),
    );
  }
}

/// The "AI" tag next to Chumme's name, so nobody takes its comments for a
/// member's.
class ChummeAiBadge extends StatelessWidget {
  const ChummeAiBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: c.brandPrimary.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(ChummeRadius.sm),
      ),
      child: Text(
        'AI',
        style: TextStyle(
          fontSize: ChummeType.caption,
          fontWeight: FontWeight.w700,
          color: c.brandPrimary,
          height: 1.3,
        ),
      ),
    );
  }
}

/// "Chumme is thinking…" under a post while its answer is on the way. Laid
/// out like a comment, so the answer takes its place.
class ChummeThinkingRow extends StatelessWidget {
  const ChummeThinkingRow({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: true,
      label: 'Chumme is thinking',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          ChummeSpace.s4,
          ChummeSpace.s3,
          ChummeSpace.s4,
          ChummeSpace.s1,
        ),
        child: Row(
          spacing: ChummeSpace.s3,
          children: [
            const ChummeAssistantAvatar(),
            Text(
              'Chumme is thinking…',
              style: t.bodyMedium?.copyWith(color: c.textMuted, fontStyle: FontStyle.italic),
            ),
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2, color: c.brandPrimary),
            ),
          ],
        ),
      ),
    );
  }
}
