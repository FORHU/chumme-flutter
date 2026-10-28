import 'dart:async';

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

/// Ask for a password-reset code. Port of RN
/// `modules/auth/components/ForgotPasswordScreen.tsx`.
///
/// Like RN, it first probes the address with the resend-verification call so
/// an unknown email gets "No account found" instead of a code that never comes.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _email = TextEditingController();
  String _emailError = '';
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (_busy) return;
    final email = _email.text.trim();
    final err = validateEmail(email);
    if (err.isNotEmpty) return setState(() => _emailError = err);

    setState(() => _busy = true);
    final repo = ref.read(authRepositoryProvider);
    try {
      try {
        final probe = await repo.resendVerificationOtp(email);
        if (probe.toLowerCase().contains('user not found')) {
          return setState(() => _emailError = 'No account found with this email');
        }
      } on ApiException catch (e) {
        if (e.message.toLowerCase().contains('user not found')) {
          return setState(() => _emailError = 'No account found with this email');
        }
        // Any other probe failure: carry on and let forgot-password decide.
      }
      await repo.forgotPassword(email);
      if (!mounted) return;
      unawaited(
        context.push(
          Routes.withQuery(Routes.verifyOtp, {'email': email, 'type': OtpFlow.forgotPassword}),
        ),
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _emailError = errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Forgot Password',
      subtitle: 'Don\'t worry! Enter the email associated with your account.',
      onBack: () => context.canPop() ? context.pop() : context.go(Routes.login),
      children: [
        AuthTextField(
          controller: _email,
          hint: 'Email address',
          icon: PhosphorIconsRegular.envelopeSimple,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          textInputAction: TextInputAction.send,
          error: _emailError,
          onChanged: (v) => setState(() {
            if (_emailError.isNotEmpty) _emailError = validateEmail(v.trim());
          }),
          onSubmitted: (_) => _sendCode(),
        ),
        const SizedBox(height: ChummeSpace.s4),
        SizedBox(
          width: double.infinity,
          child: ChummeButton(
            label: _busy ? 'Sending...' : 'Send Code',
            size: ChummeButtonSize.lg,
            loading: _busy,
            onPressed: (_email.text.trim().isNotEmpty && _emailError.isEmpty) ? _sendCode : null,
          ),
        ),
        const SizedBox(height: ChummeSpace.s4),
        AuthLinkRow(
          prompt: 'Remember password? ',
          action: 'Log In',
          onTap: () => context.canPop() ? context.pop() : context.go(Routes.login),
        ),
      ],
    );
  }
}
