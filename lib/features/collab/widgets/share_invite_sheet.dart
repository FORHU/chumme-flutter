import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';

/// The link a friend opens to join [studioId]. Same shape as RN's
/// (`chumme://collaboration/join-private-room?studioId=…&code=…`), so the RN
/// app can open it. Public rooms have no code.
String studioInviteUrl(String studioId, {String? inviteCode}) => Uri(
  scheme: 'chumme',
  host: 'collaboration',
  path: 'join-private-room',
  queryParameters: {
    'studioId': studioId,
    if (inviteCode != null && inviteCode.isNotEmpty) 'code': inviteCode,
  },
).toString();

/// Share a room: the code (private rooms only) and the invite link, each one
/// tap to copy. RN `ShareCodeScreen`.
///
/// Not ported: "Share via Message", which needs the system share sheet
/// (`share_plus`, not a dependency yet).
Future<void> showShareInviteSheet(
  BuildContext context, {
  required String inviteUrl,
  String? inviteCode,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _ShareInvite(inviteUrl: inviteUrl, inviteCode: inviteCode ?? ''),
);

class _ShareInvite extends StatefulWidget {
  const _ShareInvite({required this.inviteUrl, required this.inviteCode});

  final String inviteUrl;
  final String inviteCode;

  @override
  State<_ShareInvite> createState() => _ShareInviteState();
}

class _ShareInviteState extends State<_ShareInvite> {
  bool _codeCopied = false;
  bool _linkCopied = false;

  Future<void> _copy(String text, {required bool code}) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    unawaited(HapticFeedback.lightImpact());
    setState(() => code ? _codeCopied = true : _linkCopied = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    setState(() => code ? _codeCopied = false : _linkCopied = false);
  }

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    final hasCode = widget.inviteCode.isNotEmpty;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(ChummeSpace.s5, 0, ChummeSpace.s5, ChummeSpace.s6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: ChummeSpace.s3,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: ChummeSpace.s2,
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: c.pink500,
                child: Icon(PhosphorIconsBold.shareNetwork, size: 16, color: c.textPrimary),
              ),
              Text(
                hasCode ? 'Share Room Code' : 'Share Room Invite',
                style: t.titleSmall?.copyWith(color: c.brandPrimary),
              ),
            ],
          ),
          const SizedBox(height: ChummeSpace.s2),
          // Public rooms have no code; a row of dashes there would look broken.
          if (hasCode)
            Container(
              padding: const EdgeInsets.all(ChummeSpace.s7),
              decoration: BoxDecoration(
                color: chumme.fills.brandBtn.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: chumme.fills.brandBtn.withValues(alpha: 0.2)),
              ),
              child: Column(
                children: [
                  Text(
                    'ROOM CODE',
                    style: t.bodySmall?.copyWith(
                      color: c.textSecondary,
                      fontSize: 12,
                      letterSpacing: 1,
                    ),
                  ),
                  const SizedBox(height: ChummeSpace.s3),
                  SelectableText(
                    widget.inviteCode,
                    style: t.displayMedium?.copyWith(
                      color: c.brandPrimary,
                      letterSpacing: 4,
                      fontSize: 44,
                    ),
                  ),
                  const SizedBox(height: ChummeSpace.s2),
                  Text(
                    'Share this code with your friends',
                    style: t.bodySmall?.copyWith(color: c.textSecondary, fontSize: 12),
                  ),
                ],
              ),
            ),
          Column(
            children: [
              Text('Invite Your Friends', style: t.titleSmall),
              const SizedBox(height: ChummeSpace.s2),
              Text(
                hasCode
                    ? 'Share the link or code so your friends can join and sing together'
                    : 'Share the link so your friends can join and sing together',
                textAlign: TextAlign.center,
                style: t.bodyMedium?.copyWith(color: c.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: ChummeSpace.s2),
          if (hasCode)
            ChummeButton(
              size: ChummeButtonSize.lg,
              label: _codeCopied ? 'Copied to Clipboard!' : 'Copy Room Code',
              onPressed: () => _copy(widget.inviteCode, code: true),
            ),
          if (widget.inviteUrl.isNotEmpty)
            ChummeButton(
              size: ChummeButtonSize.lg,
              variant: hasCode ? ChummeButtonVariant.secondary : ChummeButtonVariant.primary,
              label: _linkCopied ? 'Link Copied!' : 'Copy Invite Link',
              onPressed: () => _copy(widget.inviteUrl, code: false),
            ),
        ],
      ),
    );
  }
}
