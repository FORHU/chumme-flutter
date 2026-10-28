import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/api/error_message.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/auth_repository.dart';
import '../data/auth_validation.dart';
import '../widgets/auth_widgets.dart';

/// Choose a new password with the code from Verify OTP. Port of RN
/// `modules/auth/components/ResetPasswordScreen.tsx`. Ends on Login.
class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key, required this.email, required this.otpCode});

  final String email;
  final String otpCode;

  @override
  ConsumerState<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _confirmFocus = FocusNode();
  String _passwordError = '';
  String _confirmError = '';
  bool _busy = false;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  bool get _valid {
    final p = _password.text.trim();
    final c = _confirm.text.trim();
    return p.isNotEmpty &&
        c.isNotEmpty &&
        _passwordError.isEmpty &&
        _confirmError.isEmpty &&
        validatePassword(p).isEmpty &&
        p == c;
  }

  Future<void> _reset() async {
    if (_busy) return;
    final p = _password.text.trim();
    final passErr = validatePassword(p);
    if (passErr.isNotEmpty) return setState(() => _passwordError = passErr);
    final confirmErr = validateConfirmPassword(p, _confirm.text.trim());
    if (confirmErr.isNotEmpty) return setState(() => _confirmError = confirmErr);

    setState(() => _busy = true);
    try {
      await ref.read(authRepositoryProvider).resetPassword(widget.email, widget.otpCode, p);
      if (mounted) context.go(Routes.login);
    } on ApiException catch (e) {
      if (mounted) setState(() => _passwordError = errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Reset\nPassword',
      subtitle: 'Please enter your new password below.',
      onBack: () => context.canPop() ? context.pop() : context.go(Routes.login),
      children: [
        AuthTextField(
          controller: _password,
          hint: 'New Password',
          icon: PhosphorIconsRegular.lockSimple,
          password: true,
          autofillHints: const [AutofillHints.newPassword],
          maxLength: AuthLimits.maxPassword,
          error: _passwordError,
          onChanged: (v) => setState(() {
            _passwordError = '';
            if (_confirm.text.isNotEmpty) {
              _confirmError = validateConfirmPassword(v.trim(), _confirm.text.trim());
            }
          }),
          onSubmitted: (_) => _confirmFocus.requestFocus(),
        ),
        PasswordChecklist(password: _password.text.trim()),
        AuthTextField(
          controller: _confirm,
          focusNode: _confirmFocus,
          hint: 'Confirm New Password',
          icon: PhosphorIconsRegular.lockSimple,
          password: true,
          textInputAction: TextInputAction.go,
          autofillHints: const [AutofillHints.newPassword],
          maxLength: AuthLimits.maxPassword,
          error: _confirmError,
          onChanged: (v) => setState(
            () => _confirmError = validateConfirmPassword(_password.text.trim(), v.trim()),
          ),
          onSubmitted: (_) => _valid ? _reset() : null,
        ),
        const SizedBox(height: ChummeSpace.s4),
        SizedBox(
          width: double.infinity,
          child: ChummeButton(
            label: _busy ? 'Resetting...' : 'Reset Password',
            size: ChummeButtonSize.lg,
            loading: _busy,
            onPressed: _valid ? _reset : null,
          ),
        ),
        const SizedBox(height: ChummeSpace.s4),
        AuthLinkRow(
          prompt: 'Remember password? ',
          action: 'Log In',
          onTap: () => context.go(Routes.login),
        ),
      ],
    );
  }
}
