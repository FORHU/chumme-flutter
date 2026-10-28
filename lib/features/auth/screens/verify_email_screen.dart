import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/api/error_message.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/auth_repository.dart';
import '../widgets/auth_widgets.dart';

/// "Verify your email": makes sure a code was sent, then hands over to Verify
/// OTP. Port of RN `modules/auth/components/VerifyEmailScreen.tsx`.
///
/// Arrives with `codeSent=1` from signup and from an unverified login, where
/// the server already emailed a code. Otherwise it sends one on open. If the
/// server says the address is already verified, it offers Go to Login.
class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key, required this.email, required this.codeAlreadySent});

  final String email;
  final bool codeAlreadySent;

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  late bool _sent = widget.codeAlreadySent;
  bool _sending = false;
  bool _alreadyVerified = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.email.isNotEmpty && !widget.codeAlreadySent) _sendCode();
  }

  Future<void> _sendCode() async {
    if (_sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final message = await ref.read(authRepositoryProvider).resendVerificationOtp(widget.email);
      _markResult(alreadyVerified: message.toLowerCase().contains('already verified'));
    } on ApiException catch (e) {
      if (e.message.toLowerCase().contains('already verified')) {
        _markResult(alreadyVerified: true);
      } else if (mounted) {
        setState(() {
          _error = errorMessage(e);
          _sent = false;
        });
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _markResult({required bool alreadyVerified}) {
    if (!mounted) return;
    setState(() {
      _alreadyVerified = alreadyVerified;
      _sent = !alreadyVerified;
    });
  }

  void _continue() {
    if (_alreadyVerified) return context.go(Routes.login);
    if (!_sent) {
      return setState(
        () => _error =
            'No verification code was sent to this email. Please check the address and try again.',
      );
    }
    context.push(
      Routes.withQuery(Routes.verifyOtp, {
        'email': widget.email,
        'type': OtpFlow.emailVerification,
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final subtitle = _alreadyVerified
        ? 'Your email has been verified successfully. You can now log in to your account.'
        : _sending
        ? 'Sending a verification code to ${widget.email.isEmpty ? 'your email' : widget.email}...'
        : _sent
        ? 'Enter the verification code sent to your email.'
        : 'We couldn’t send a verification code to this email. Please check the address.';
    return AuthScaffold(
      title: _alreadyVerified ? 'Email Verified' : 'Verify Your\nEmail',
      subtitle: subtitle,
      onBack: () => context.go(Routes.login),
      children: [
        AuthErrorText(_error),
        SizedBox(
          width: double.infinity,
          child: ChummeButton(
            label: _alreadyVerified ? 'Go to Login' : 'Continue',
            size: ChummeButtonSize.lg,
            loading: _sending,
            onPressed: (_sending || (!_alreadyVerified && !_sent)) ? null : _continue,
          ),
        ),
      ],
    );
  }
}
