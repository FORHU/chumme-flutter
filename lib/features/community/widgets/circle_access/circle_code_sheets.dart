import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/api/error_message.dart';
import '../../../../ds/chumme_theme.dart';
import '../../../../ds/sheets.dart';
import '../../../../ds/toast.dart';
import '../../../../ds/tokens.dart';
import '../../../../ds/widgets/widgets.dart';
import '../../data/circle_drafts.dart';
import '../../data/room_category.dart';
import '../../providers/circle_actions.dart';

/// Asks for a private Circle's code and unlocks it. True once unlocked; a
/// wrong code keeps the sheet open and says why beside the field.
Future<bool> showCircleCodeEntry(BuildContext context, RoomCategory circle) async {
  final unlocked = await showChummeSheet<bool>(
    context,
    builder: (_) => _CodeEntrySheet(circle: circle),
  );
  return unlocked ?? false;
}

/// The owner's view of a private Circle's code, to copy and pass on. [code]
/// stands in when [circle] came back without one (just created).
Future<void> showCircleCode(BuildContext context, RoomCategory circle, {String? code}) =>
    showChummeSheet<void>(
      context,
      builder: (_) => _CodeShareSheet(circle: circle, code: code ?? circle.code),
    );

class _CodeEntrySheet extends ConsumerStatefulWidget {
  const _CodeEntrySheet({required this.circle});

  final RoomCategory circle;

  @override
  ConsumerState<_CodeEntrySheet> createState() => _CodeEntrySheetState();
}

class _CodeEntrySheetState extends ConsumerState<_CodeEntrySheet> {
  final _code = TextEditingController();
  String? _error;
  bool _joining = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  bool get _complete => _code.text.length == circleCodeLength;

  Future<void> _submit() async {
    if (!_complete || _joining) return;
    setState(() {
      _joining = true;
      _error = null;
    });
    String? error;
    try {
      await ref.read(circleActionsProvider).joinCircle(widget.circle.id, _code.text);
    } catch (e) {
      error = errorMessage(e, fallback: 'That code didn’t work. Check it with the owner.');
    }
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
      return;
    }
    unawaited(HapticFeedback.heavyImpact());
    setState(() {
      _joining = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final error = _error;

    return Padding(
      padding: const EdgeInsets.fromLTRB(ChummeSpace.s5, 0, ChummeSpace.s5, ChummeSpace.s6),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Enter the circle code',
                style: t.titleMedium?.copyWith(fontSize: ChummeType.title),
              ),
            ),
            const SizedBox(height: ChummeSpace.s1),
            Text(
              '“${widget.circle.name}” is private. Ask its owner for the '
              '$circleCodeLength-character code.',
              style: t.bodyMedium?.copyWith(color: c.textSecondary, height: 1.5),
            ),
            const SizedBox(height: ChummeSpace.s5),
            TextField(
              controller: _code,
              autofocus: true,
              enabled: !_joining,
              textAlign: TextAlign.center,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.go,
              autocorrect: false,
              style: t.headlineSmall?.copyWith(
                fontSize: ChummeType.title,
                fontWeight: FontWeight.w600,
                letterSpacing: 8,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
                TextInputFormatter.withFunction(
                  (old, value) => value.copyWith(text: value.text.toUpperCase()),
                ),
                LengthLimitingTextInputFormatter(circleCodeLength),
              ],
              // Fixing the code clears the error.
              onChanged: (_) => setState(() => _error = null),
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                hintText: 'ABC123',
                counterText: '',
                semanticCounterText: '',
                errorText: error,
                errorMaxLines: 3,
              ),
            ),
            const SizedBox(height: ChummeSpace.s5),
            ChummeButton(
              label: 'Unlock circle',
              size: ChummeButtonSize.lg,
              loading: _joining,
              onPressed: _complete && !_joining ? _submit : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _CodeShareSheet extends StatelessWidget {
  const _CodeShareSheet({required this.circle, required this.code});

  final RoomCategory circle;
  final String? code;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final code = this.code;

    return Padding(
      padding: const EdgeInsets.fromLTRB(ChummeSpace.s5, 0, ChummeSpace.s5, ChummeSpace.s6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text('Circle code', style: t.titleMedium?.copyWith(fontSize: ChummeType.title)),
          ),
          const SizedBox(height: ChummeSpace.s1),
          Text(
            code == null
                ? 'The code for “${circle.name}” didn’t come through. Try again in a moment.'
                : 'Only people with this code can join “${circle.name}”. Share it with '
                      'whoever you want in.',
            style: t.bodyMedium?.copyWith(color: c.textSecondary, height: 1.5),
          ),
          if (code != null) ...[
            const SizedBox(height: ChummeSpace.s5),
            Container(
              padding: const EdgeInsets.symmetric(vertical: ChummeSpace.s4),
              decoration: BoxDecoration(
                color: c.textPrimary.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: c.borderSubtle),
              ),
              child: SelectableText(
                code,
                textAlign: TextAlign.center,
                style: t.headlineSmall?.copyWith(
                  fontSize: ChummeType.title,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 8,
                ),
              ),
            ),
            const SizedBox(height: ChummeSpace.s5),
            ChummeButton(
              label: 'Copy code',
              size: ChummeButtonSize.lg,
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: code));
                if (context.mounted) ScaffoldMessenger.maybeOf(context)?.toast('Code copied');
              },
            ),
          ],
        ],
      ),
    );
  }
}
