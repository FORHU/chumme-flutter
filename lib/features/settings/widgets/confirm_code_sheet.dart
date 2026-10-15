import 'package:flutter/material.dart';

import '../../../core/api/api_exception.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../../auth/data/auth_validation.dart';
import '../../auth/widgets/auth_widgets.dart';

/// The redeem step of a two-step credential change: enter the emailed code.
/// Port of RN `modules/settings/components/ConfirmOtpModal.tsx`, as a bottom
/// sheet. Knows nothing about what it confirms; the caller supplies the copy.
///
/// [onConfirm] throws [ApiException] for a bad code; the message shows inline
/// and the digits clear. Returns true once confirmed, false if dismissed.
Future<bool> showConfirmCodeSheet(
  BuildContext context, {
  required String title,
  required String message,
  required String sentTo,
  required String confirmLabel,
  required Future<void> Function(String code) onConfirm,
  Future<void> Function()? onResend,
}) async {
  final confirmed = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ConfirmCodeSheet(
      title: title,
      message: message,
      sentTo: sentTo,
      confirmLabel: confirmLabel,
      onConfirm: onConfirm,
      onResend: onResend,
    ),
  );
  return confirmed ?? false;
}

class _ConfirmCodeSheet extends StatefulWidget {
  const _ConfirmCodeSheet({
    required this.title,
    required this.message,
    required this.sentTo,
    required this.confirmLabel,
    required this.onConfirm,
    required this.onResend,
  });

  final String title;
  final String message;
  final String sentTo;
  final String confirmLabel;
  final Future<void> Function(String code) onConfirm;
  final Future<void> Function()? onResend;

  @override
  State<_ConfirmCodeSheet> createState() => _ConfirmCodeSheetState();
}

class _ConfirmCodeSheetState extends State<_ConfirmCodeSheet> {
  final _code = TextEditingController();
  String _error = '';
  bool _busy = false;
  bool _resending = false;
  bool _resent = false;

  @override
  void initState() {
    super.initState();
    _code.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  bool get _complete => _code.text.length == AuthLimits.otpLength;

  Future<void> _submit() async {
    if (!_complete || _busy) return;
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await widget.onConfirm(_code.text);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      // The next attempt starts from an empty field, not six backspaces.
      _code.clear();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    final resend = widget.onResend;
    if (resend == null || _resending) return;
    setState(() {
      _resending = true;
      _error = '';
    });
    try {
      await resend();
      _code.clear();
      if (mounted) setState(() => _resent = true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(ChummeSpace.s5, 0, ChummeSpace.s5, ChummeSpace.s5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: ChummeSpace.s3,
            children: [
              Semantics(
                header: true,
                child: Text(widget.title, style: t.titleLarge?.copyWith(color: c.textPrimary)),
              ),
              Text.rich(
                TextSpan(
                  text: '${widget.message} ',
                  children: [
                    // Verbatim, so a typo in the address is easy to spot.
                    TextSpan(
                      text: widget.sentTo,
                      style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                style: t.bodyMedium?.copyWith(color: c.textSecondary),
              ),
              const SizedBox(height: ChummeSpace.s1),
              OtpInput(controller: _code, onCompleted: (_) => _submit()),
              if (_error.isNotEmpty)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _error,
                    style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error),
                  ),
                ),
              if (_resent && _error.isEmpty)
                Text('We sent a new code.', style: t.bodySmall?.copyWith(color: c.textMuted)),
              SizedBox(
                width: double.infinity,
                child: ChummeButton(
                  label: widget.confirmLabel,
                  size: ChummeButtonSize.lg,
                  loading: _busy,
                  onPressed: _complete ? _submit : null,
                ),
              ),
              if (widget.onResend != null)
                Center(
                  child: TextButton(
                    onPressed: _resending ? null : _resend,
                    child: Text(_resending ? 'Sending…' : 'Send a new code'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
