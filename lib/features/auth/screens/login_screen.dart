import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/env.dart';
import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/api/error_message.dart';
import '../../../core/auth/auth_api.dart';
import '../../../core/auth/auth_session.dart';
import '../../../core/auth/google_sign_in_service.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/auth_validation.dart';
import '../widgets/auth_widgets.dart';

/// Email + password login. Port of RN `modules/auth/components/LoginScreen.tsx`.
///
/// After a successful login the router decides where to go: Circles, or the
/// mic-permission step for a user who hasn't finished onboarding. An account
/// that isn't verified yet goes to Verify email instead.
///
/// "Continue with Google" sits under the form when Google Sign-In is
/// configured ([GoogleSignInService.isAvailable]). A muted looping video
/// (`Login.mp4` on the CDN) plays behind the form, same as Signup.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  String _emailError = '';
  String _passwordError = '';
  bool _busy = false;
  bool _googleBusy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      _email.text.trim().isNotEmpty && _password.text.isNotEmpty && _emailError.isEmpty;

  Future<void> _submit() async {
    if (_busy || _googleBusy) return;
    final email = _email.text.trim();
    final password = _password.text.trim();
    final emailErr = validateEmail(email);
    if (emailErr.isNotEmpty) return setState(() => _emailError = emailErr);
    if (password.isEmpty) return setState(() => _passwordError = 'Password is required');

    setState(() => _busy = true);
    try {
      final result = await ref.read(authApiProvider).login(email, password);
      if (!mounted) return;
      switch (result) {
        case LoginSuccess(:final tokens):
          await ref.read(authSessionProvider.notifier).signIn(tokens);
        case LoginNeedsVerification(email: final verifyEmail):
          unawaited(
            context.push(
              Routes.withQuery(Routes.verifyEmail, {
                'email': verifyEmail ?? email,
                'codeSent': '1',
              }),
            ),
          );
        case LoginRejected(:final message):
          final msg = message ?? '';
          switch (classifyLoginError(msg)) {
            case LoginErrorField.email:
              setState(() => _emailError = msg);
            case LoginErrorField.password:
              setState(() => _passwordError = msg);
            case LoginErrorField.alert:
              await showAuthError(context, msg.isEmpty ? 'Invalid email or password' : msg);
          }
      }
    } on ApiException catch (e) {
      if (mounted) await showAuthError(context, errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Google account picker, then `POST /auth/google-sso` with its ID token.
  /// The response is handled like a password login: a session, or a message.
  Future<void> _signInWithGoogle() async {
    if (_busy || _googleBusy) return;
    setState(() => _googleBusy = true);
    try {
      final outcome = await ref.read(googleSignInServiceProvider).signIn();
      if (!mounted) return;
      switch (outcome) {
        case GoogleSignInCancelled():
          return;
        case GoogleSignInFailed(:final message):
          await showAuthError(context, message);
        case GoogleSignInToken(:final idToken):
          final result = await ref.read(authApiProvider).loginWithGoogle(idToken);
          if (!mounted) return;
          switch (result) {
            case LoginSuccess(:final tokens):
              await ref.read(authSessionProvider.notifier).signIn(tokens);
            case LoginNeedsVerification(:final email):
              if (email == null) {
                await showAuthError(context, 'Please verify your email before signing in.');
              } else {
                unawaited(
                  context.push(
                    Routes.withQuery(Routes.verifyEmail, {'email': email, 'codeSent': '1'}),
                  ),
                );
              }
            case LoginRejected(:final message):
              final msg = message ?? '';
              await showAuthError(context, msg.isEmpty ? 'Failed to sign in with Google' : msg);
          }
      }
    } on ApiException catch (e) {
      if (mounted) await showAuthError(context, errorMessage(e));
    } finally {
      if (mounted) setState(() => _googleBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.chumme.colors;
    return AuthScaffold(
      title: 'Log In',
      backgroundVideoUrl: Env.cdnAsset('Login.mp4'),
      subtitle: 'Welcome back! We missed you.',
      children: [
        AutofillGroup(
          child: Column(
            children: [
              AuthTextField(
                controller: _email,
                hint: 'Email address',
                icon: PhosphorIconsRegular.envelopeSimple,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                error: _emailError,
                onChanged: (v) => setState(() {
                  if (_emailError.isNotEmpty) _emailError = validateEmail(v.trim());
                }),
                onSubmitted: (_) => _passwordFocus.requestFocus(),
              ),
              AuthTextField(
                controller: _password,
                focusNode: _passwordFocus,
                hint: 'Password',
                icon: PhosphorIconsRegular.lockSimple,
                password: true,
                textInputAction: TextInputAction.go,
                autofillHints: const [AutofillHints.password],
                error: _passwordError,
                onChanged: (_) => setState(() => _passwordError = ''),
                onSubmitted: (_) => _canSubmit ? _submit() : null,
              ),
            ],
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => context.push(Routes.forgotPassword),
            child: Text(
              'Forgot password?',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: colors.textSecondary),
            ),
          ),
        ),
        const SizedBox(height: ChummeSpace.s4),
        SizedBox(
          width: double.infinity,
          child: ChummeButton(
            label: _busy ? 'Logging in...' : 'Login',
            size: ChummeButtonSize.lg,
            loading: _busy,
            semanticLabel: _busy ? 'Logging in, please wait' : 'Log in',
            onPressed: _canSubmit && !_googleBusy ? _submit : null,
          ),
        ),
        if (ref.watch(googleSignInServiceProvider).isAvailable) ...[
          const SizedBox(height: ChummeSpace.s6),
          const AuthDivider('Or continue with'),
          const SizedBox(height: ChummeSpace.s6),
          GoogleSignInButton(loading: _googleBusy, onPressed: _busy ? null : _signInWithGoogle),
        ],
        const SizedBox(height: ChummeSpace.s6),
        AuthLinkRow(
          prompt: 'New to Chumme? ',
          action: 'Create Account',
          onTap: () => context.push(Routes.signup),
        ),
        if (kDebugMode)
          Center(
            child: ChummeButton(
              label: 'Design system',
              variant: ChummeButtonVariant.ghost,
              size: ChummeButtonSize.sm,
              onPressed: () => context.push(Routes.designSystem),
            ),
          ),
      ],
    );
  }
}
