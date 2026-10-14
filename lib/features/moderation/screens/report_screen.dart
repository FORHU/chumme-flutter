import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/auth/auth_session.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/moderation_models.dart';
import '../data/moderation_repository.dart';
import '../providers/blocked_users_provider.dart';
import '../widgets/block_prompts.dart';
import '../widgets/report_reason_copy.dart';

/// Report a message or an account. Port of RN `app/report.tsx`, opened from
/// the chat message menu and the profile "⋯" menu.
///
/// Two steps on one screen: pick a reason (plus optional details), then a
/// confirmation that also offers to block the person, since that's usually
/// what the reporter wants next.
///
/// Added over RN: leaving with details typed asks before throwing them away.
class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({
    super.key,
    required this.targetType,
    required this.targetId,
    this.userId,
    this.name,
    this.username,
    this.preview,
  });

  final ReportTargetType targetType;
  final String targetId;

  /// The person responsible, offered for blocking once the report is sent.
  final String? userId;
  final String? name;
  final String? username;

  /// A short excerpt of a reported message, so the reporter can confirm it.
  final String? preview;

  static const detailsMax = 500;

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  final _details = TextEditingController();
  ReportReason? _reason;
  bool _submitting = false;
  bool _done = false;

  late final _person = ModerationTarget(
    id: widget.userId ?? '',
    name: widget.name,
    username: widget.username,
  );

  @override
  void initState() {
    super.initState();
    // Rebuild so PopScope knows whether there's a draft to protect.
    _details.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  bool get _hasDraft => !_done && _details.text.trim().isNotEmpty;

  Future<void> _submit() async {
    final reason = _reason;
    if (reason == null || _submitting || widget.targetId.isEmpty) return;
    setState(() => _submitting = true);
    try {
      await ref
          .read(moderationRepositoryProvider)
          .submitReport(
            targetType: widget.targetType,
            targetId: widget.targetId,
            reason: reason,
            details: _details.text,
          );
      if (mounted) setState(() => _done = true);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Report not sent. ${e.message}')));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _confirmDiscard() async {
    final navigator = Navigator.of(context);
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard report?'),
        content: const Text('What you’ve written won’t be sent.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard ?? false) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final me = ref.watch(currentUserProvider)?.id;
    final canBlock = _person.id.isNotEmpty && _person.id != me;

    return PopScope(
      canPop: !_hasDraft,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: Scaffold(
        appBar: AppBar(
          centerTitle: true,
          leading: IconButton(
            tooltip: _done ? 'Close' : 'Cancel report',
            icon: const Icon(PhosphorIconsRegular.x),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          title: const Text('Report'),
        ),
        body: AnimatedSwitcher(
          duration: reduceMotion ? Duration.zero : ChummeMotion.state,
          switchInCurve: ChummeMotion.stateCurve,
          child: _done
              ? _DoneView(
                  key: const ValueKey('done'),
                  person: _person,
                  canBlock: canBlock,
                  onClose: () => Navigator.of(context).maybePop(),
                )
              : _form(context),
        ),
      ),
    );
  }

  Widget _form(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final handle = _person.handle;
    final preview = widget.preview;
    final reason = _reason;

    return Column(
      key: const ValueKey('form'),
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              ChummeSpace.s5,
              ChummeSpace.s2,
              ChummeSpace.s5,
              ChummeSpace.s6,
            ),
            children: [
              Semantics(
                header: true,
                child: Text(
                  reportQuestion(widget.targetType),
                  style: t.titleLarge?.copyWith(color: c.textPrimary),
                ),
              ),
              const SizedBox(height: ChummeSpace.s2),
              Text(
                'Your report is anonymous'
                '${handle.isNotEmpty ? ' — $handle won’t know it was you' : ''}. '
                'If someone is in immediate danger, contact local emergency services.',
                style: t.bodySmall?.copyWith(color: c.textMuted, height: 1.5),
              ),
              if (widget.targetType == ReportTargetType.message &&
                  preview != null &&
                  preview.isNotEmpty) ...[
                const SizedBox(height: ChummeSpace.s4),
                _MessagePreview(author: handle, text: preview),
              ],
              const SizedBox(height: ChummeSpace.s4),
              for (final option in ReportReason.values) ...[
                _ReasonTile(
                  reason: option,
                  selected: option == reason,
                  onTap: _submitting ? null : () => setState(() => _reason = option),
                ),
                const SizedBox(height: ChummeSpace.s2),
              ],
              AnimatedSize(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : ChummeMotion.state,
                curve: ChummeMotion.stateCurve,
                alignment: Alignment.topCenter,
                child: reason == null
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.only(top: ChummeSpace.s3),
                        child: TextField(
                          controller: _details,
                          enabled: !_submitting,
                          maxLength: ReportScreen.detailsMax,
                          minLines: 3,
                          maxLines: 6,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: InputDecoration(
                            labelText: reason == ReportReason.other
                                ? 'What’s wrong? (optional)'
                                : 'Anything else we should know? (optional)',
                            floatingLabelBehavior: FloatingLabelBehavior.always,
                            alignLabelWithHint: true,
                            hintText: 'Add details',
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
        _Footer(
          child: ChummeButton(
            label: 'Submit report',
            size: ChummeButtonSize.lg,
            loading: _submitting,
            semanticLabel: reason == null ? 'Submit report. Choose a reason first' : null,
            onPressed: reason == null ? null : _submit,
          ),
        ),
      ],
    );
  }
}

/// The sticky bottom bar holding the primary action.
class _Footer extends StatelessWidget {
  const _Footer({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.bgApp,
        border: Border(top: BorderSide(color: c.hairlineFaint)),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: ChummeSpace.s3),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(ChummeSpace.s5, ChummeSpace.s3, ChummeSpace.s5, 0),
          child: SizedBox(width: double.infinity, child: child),
        ),
      ),
    );
  }
}

class _MessagePreview extends StatelessWidget {
  const _MessagePreview({required this.author, required this.text});

  final String author;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      label: 'Reported message: $text',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(ChummeSpace.s3),
        decoration: BoxDecoration(
          color: c.glassSurface,
          borderRadius: BorderRadius.circular(ChummeRadius.sm),
          border: BorderDirectional(start: BorderSide(color: c.brandPrimary, width: 3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            if (author.isNotEmpty) Text(author, style: t.labelMedium?.copyWith(color: c.pink300)),
            Text(
              text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: t.bodyMedium?.copyWith(color: c.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

/// One choice in the reason list: a radio row with a description.
class _ReasonTile extends StatelessWidget {
  const _ReasonTile({required this.reason, required this.selected, required this.onTap});

  final ReportReason reason;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : ChummeMotion.state;
    final radius = BorderRadius.circular(ChummeRadius.md);

    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      label: reason.label,
      hint: reason.description,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: AnimatedContainer(
            duration: duration,
            curve: ChummeMotion.stateCurve,
            constraints: const BoxConstraints(minHeight: 60),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: ChummeSpace.s3),
            decoration: BoxDecoration(
              color: selected ? c.glassSurface : c.glassSurface.withValues(alpha: 0),
              borderRadius: radius,
              border: Border.all(color: selected ? c.brandPrimary : c.borderSubtle),
            ),
            child: Row(
              spacing: 14,
              children: [
                Icon(reason.icon, size: 22, color: selected ? c.pink300 : c.textMuted),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        reason.label,
                        style: t.titleSmall?.copyWith(color: selected ? c.pink300 : c.textPrimary),
                      ),
                      Text(reason.description, style: t.bodySmall?.copyWith(color: c.textMuted)),
                    ],
                  ),
                ),
                Icon(
                  selected ? PhosphorIconsFill.radioButton : PhosphorIconsRegular.circle,
                  size: 22,
                  color: selected ? c.brandPrimary : c.fog700,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// After sending: thanks, the anonymity promise, and an offer to block.
class _DoneView extends ConsumerWidget {
  const _DoneView({super.key, required this.person, required this.canBlock, required this.onClose});

  final ModerationTarget person;
  final bool canBlock;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    final handle = person.handle;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              ChummeSpace.s6,
              ChummeSpace.s8,
              ChummeSpace.s6,
              ChummeSpace.s6,
            ),
            children: [
              Center(
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: chumme.fills.brandBtn,
                    boxShadow: chumme.shadows.btn,
                  ),
                  child: Icon(PhosphorIconsBold.check, size: 34, color: c.textOnBrand),
                ),
              ),
              const SizedBox(height: ChummeSpace.s5),
              Semantics(
                header: true,
                child: Text(
                  'Thanks for letting us know',
                  textAlign: TextAlign.center,
                  style: t.titleLarge?.copyWith(color: c.textPrimary),
                ),
              ),
              const SizedBox(height: ChummeSpace.s2),
              Text(
                'Our team will review your report. '
                '${handle.isNotEmpty ? handle : 'The person you reported'} '
                'won’t be told who reported them.',
                textAlign: TextAlign.center,
                style: t.bodyMedium?.copyWith(color: c.textMuted, height: 1.5),
              ),
              if (canBlock) ...[const SizedBox(height: ChummeSpace.s7), _BlockCard(person: person)],
            ],
          ),
        ),
        _Footer(
          child: ChummeButton(label: 'Done', size: ChummeButtonSize.lg, onPressed: onClose),
        ),
      ],
    );
  }
}

class _BlockCard extends ConsumerWidget {
  const _BlockCard({required this.person});

  final ModerationTarget person;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final error = Theme.of(context).colorScheme.error;
    final blocked = ref.watch(isBlockedProvider(person.id));
    final pending = ref.watch(blockPendingProvider.select((ids) => ids.contains(person.id)));

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surfaceCard,
        borderRadius: BorderRadius.circular(ChummeRadius.md),
        border: Border.all(color: c.borderStrong),
      ),
      child: Row(
        spacing: ChummeSpace.s3,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(shape: BoxShape.circle, color: error.withValues(alpha: 0.14)),
            child: Icon(
              blocked ? PhosphorIconsFill.prohibit : PhosphorIconsRegular.prohibit,
              size: 20,
              color: error,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  blocked ? '${person.label} is blocked' : 'Block ${person.label}?',
                  style: t.titleSmall?.copyWith(color: c.textPrimary),
                ),
                Text(
                  blocked
                      ? 'They can’t find your profile or message you.'
                      : 'Stop them finding your profile or messaging you.',
                  style: t.bodySmall?.copyWith(color: c.textMuted),
                ),
              ],
            ),
          ),
          if (!blocked)
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: error,
                side: BorderSide(color: error),
                shape: const StadiumBorder(),
                minimumSize: const Size(72, 44),
              ),
              onPressed: pending ? null : () => confirmBlock(context, ref, person),
              child: pending
                  ? SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: error),
                    )
                  : Text('Block', semanticsLabel: 'Block ${person.label}'),
            ),
        ],
      ),
    );
  }
}
