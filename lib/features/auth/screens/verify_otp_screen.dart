import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/api/error_message.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/auth_repository.dart';
import '../data/auth_validation.dart';
import '../widgets/auth_widgets.dart';

/// Enter the 6-digit code. Port of RN `modules/auth/components/VerifyOTPScreen.tsx`.
///
/// Two flows share it ([OtpFlow]):
/// - email verification: `verify-email`, then back to Login
/// - forgot password: `verify-otp`, then Reset password with the code
///
/// Resend unlocks after 60 seconds, counted from a wall-clock deadline so it
/// stays right after the app was in the background (RN does the same).
class VerifyOtpScreen extends ConsumerStatefulWidget {
  const VerifyOtpScreen({super.key, required this.email, required this.flow});

  final String email;
  final String flow;

  @override
  ConsumerState<VerifyOtpScreen> createState() => _VerifyOtpScreenState();
}

class _VerifyOtpScreenState extends ConsumerState<VerifyOtpScreen> {
  static const _cooldown = Duration(seconds: 60);

  final _code = TextEditingController();
  late DateTime _resendAt = DateTime.now().add(_cooldown);
  Timer? _ticker;
  bool _busy = false;
  String _error = '';

  bool get _isReset => widget.flow == OtpFlow.forgotPassword;
  int get _secondsLeft {
    final ms = _resendAt.difference(DateTime.now()).inMilliseconds;
    return ms <= 0 ? 0 : (ms / 1000).ceil();
  }

  @override
  void initState() {
    super.initState();
    _startTicker();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _code.dispose();
    super.dispose();
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (t) {
      if (!mounted) return t.cancel();
      setState(() {});
      if (_secondsLeft == 0) t.cancel();
    });
  }

  Future<void> _verify() async {
    if (_busy) return;
    final code = _code.text;
    if (code.length != AuthLimits.otpLength) {
      return setState(() => _error = 'Please enter the complete code');
    }
    setState(() {
      _busy = true;
      _error = '';
    });
    final repo = ref.read(authRepositoryProvider);
    try {
      if (_isReset) {
        await repo.verifyOtp(widget.email, code);
        if (!mounted) return;
        unawaited(
          context.push(
            Routes.withQuery(Routes.resetPassword, {'email': widget.email, 'otpCode': code}),
          ),
        );
      } else {
        await repo.verifyEmail(widget.email, code);
        if (mounted) context.go(Routes.login);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      if (!_isReset && e.message.toLowerCase().contains('already verified')) {
        return context.go(Routes.login);
      }
      setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    if (_secondsLeft > 0) return;
    setState(() {
      _busy = true;
      _error = '';
    });
    final repo = ref.read(authRepositoryProvider);
    try {
      if (_isReset) {
        await repo.forgotPassword(widget.email);
      } else {
        await repo.resendVerificationOtp(widget.email);
      }
      _code.clear();
      _resendAt = DateTime.now().add(_cooldown);
      _startTicker();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final seconds = _secondsLeft;
    return AuthScaffold(
      // RN shows this title for both flows.
      title: 'Verify Your\nEmail',
      subtitle:
          'We\'ve sent a 6-digit code${widget.email.isEmpty ? '' : ' to ${widget.email}'}. '
          'Please enter it below.',
      onBack: () => context.canPop() ? context.pop() : context.go(Routes.login),
      children: [
        OtpInput(controller: _code, onChanged: (_) => setState(() => _error = '')),
        const SizedBox(height: ChummeSpace.s5),
        AuthErrorText(_error),
        SizedBox(
          width: double.infinity,
          child: ChummeButton(
            label: _busy ? 'Verifying...' : 'Verify',
            size: ChummeButtonSize.lg,
            loading: _busy,
            semanticLabel: _busy ? 'Verifying code, please wait' : 'Verify code',
            onPressed: _code.text.length == AuthLimits.otpLength ? _verify : null,
          ),
        ),
        const SizedBox(height: ChummeSpace.s4),
        AuthLinkRow(
          prompt: 'Didn\'t receive the code? ',
          action: seconds == 0 ? 'Resend' : 'Resend in ${seconds}s',
          onTap: (seconds == 0 && !_busy) ? _resend : null,
        ),
      ],
    );
  }
}
