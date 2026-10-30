import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/env.dart';
import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/auth_repository.dart';
import '../data/auth_validation.dart';
import '../widgets/auth_widgets.dart';

/// Create an account. Port of RN `modules/auth/components/SignupScreen.tsx`.
///
/// Registering doesn't sign in: the server emails a code, and the user goes to
/// Verify email. The Terms box must be ticked before Register enables.
class SignupScreen extends ConsumerStatefulWidget {
  const SignupScreen({super.key});

  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends ConsumerState<SignupScreen> {
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _usernameFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _confirmFocus = FocusNode();
  late final _termsTap = TapGestureRecognizer()..onTap = () => _openLegal(Routes.terms);
  late final _privacyTap = TapGestureRecognizer()..onTap = () => _openLegal(Routes.privacyPolicy);

  String _nameError = '';
  String _usernameError = '';
  String _emailError = '';
  String _passwordError = '';
  String _confirmError = '';
  bool _agreed = false;
  String _agreeError = '';
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _username, _email, _password, _confirm]) {
      c.dispose();
    }
    for (final f in [_usernameFocus, _emailFocus, _passwordFocus, _confirmFocus]) {
      f.dispose();
    }
    _termsTap.dispose();
    _privacyTap.dispose();
    super.dispose();
  }

  void _openLegal(String route) => context.push(Routes.withQuery(route, {'readOnly': '1'}));

  bool get _valid {
    final password = _password.text.trim();
    return _name.text.trim().length >= AuthLimits.minName &&
        _username.text.trim().length >= AuthLimits.minUsername &&
        _email.text.trim().isNotEmpty &&
        password.isNotEmpty &&
        _confirm.text.trim().isNotEmpty &&
        [
          _nameError,
          _usernameError,
          _emailError,
          _passwordError,
          _confirmError,
        ].every((e) => e.isEmpty) &&
        password == _confirm.text.trim() &&
        validatePassword(password).isEmpty &&
        _agreed;
  }

  Future<void> _register() async {
    if (_busy) return;
    final name = _name.text.trim();
    final username = _username.text.trim();
    final email = _email.text.trim();
    final password = _password.text.trim();
    final confirm = _confirm.text.trim();

    // Same order as RN: stop at the first problem.
    final checks = <(String, void Function(String))>[
      (validateName(name), (e) => _nameError = e),
      (validateUsername(username), (e) => _usernameError = e),
      (validateEmail(email), (e) => _emailError = e),
      (validatePassword(password), (e) => _passwordError = e),
      (validateConfirmPassword(password, confirm), (e) => _confirmError = e),
    ];
    for (final (error, set) in checks) {
      if (error.isNotEmpty) return setState(() => set(error));
    }
    if (!_agreed) {
      return setState(
        () => _agreeError = 'Please agree to the Terms of Service and Privacy Policy',
      );
    }

    setState(() => _busy = true);
    try {
      await ref
          .read(authRepositoryProvider)
          .register(name: name, username: username, email: email, password: password);
      if (!mounted) return;
      context.replace(Routes.withQuery(Routes.verifyEmail, {'email': email, 'codeSent': '1'}));
    } on ApiException catch (e) {
      if (!mounted) return;
      final placed = classifySignupError(e.message);
      switch (placed.field) {
        case SignupErrorField.alert:
          await showAuthError(context, placed.message);
        case SignupErrorField.email:
          setState(() => _emailError = placed.message);
        case SignupErrorField.username:
          setState(() => _usernameError = placed.message);
        case SignupErrorField.password:
          setState(() => _passwordError = placed.message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toggleAgreed() => setState(() {
    _agreed = !_agreed;
    _agreeError = '';
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.chumme.colors;
    final text = Theme.of(context).textTheme;
    final link = text.bodyMedium?.copyWith(color: colors.brandPrimary, fontWeight: ChummeType.bold);
    return AuthScaffold(
      title: 'Create Account',
      backgroundVideoUrl: Env.cdnAsset('Login.mp4'),
      onBack: () => context.canPop() ? context.pop() : context.go(Routes.login),
      children: [
        AutofillGroup(
          child: Column(
            children: [
              AuthTextField(
                controller: _name,
                hint: 'Full Name',
                icon: PhosphorIconsRegular.user,
                textCapitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.name],
                maxLength: AuthLimits.maxName,
                error: _nameError,
                onChanged: (_) => setState(() => _nameError = ''),
                onSubmitted: (_) => _usernameFocus.requestFocus(),
              ),
              AuthTextField(
                controller: _username,
                focusNode: _usernameFocus,
                hint: 'Username',
                icon: PhosphorIconsRegular.user,
                autofillHints: const [AutofillHints.newUsername],
                maxLength: AuthLimits.maxUsername,
                error: _usernameError,
                onChanged: (_) => setState(() => _usernameError = ''),
                onSubmitted: (_) => _emailFocus.requestFocus(),
              ),
              AuthTextField(
                controller: _email,
                focusNode: _emailFocus,
                hint: 'Email address',
                icon: PhosphorIconsRegular.envelopeSimple,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                maxLength: AuthLimits.maxEmail,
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
                hint: 'Confirm Password',
                icon: PhosphorIconsRegular.lockSimple,
                password: true,
                textInputAction: TextInputAction.go,
                autofillHints: const [AutofillHints.newPassword],
                maxLength: AuthLimits.maxPassword,
                error: _confirmError,
                onChanged: (v) => setState(
                  () => _confirmError = validateConfirmPassword(_password.text.trim(), v.trim()),
                ),
                onSubmitted: (_) => _register(),
              ),
            ],
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Checkbox(
              value: _agreed,
              onChanged: (_) => _toggleAgreed(),
              semanticLabel: 'I agree to the Terms of Service and Privacy Policy',
            ),
            Expanded(
              // The checkbox is what a screen reader toggles; the sentence
              // keeps only its two links.
              child: GestureDetector(
                onTap: _toggleAgreed,
                excludeFromSemantics: true,
                child: Text.rich(
                  TextSpan(
                    style: text.bodyMedium?.copyWith(color: colors.textSecondary),
                    children: [
                      const TextSpan(text: 'I agree to the '),
                      TextSpan(text: 'Terms of Service', style: link, recognizer: _termsTap),
                      const TextSpan(text: ' and '),
                      TextSpan(text: 'Privacy Policy', style: link, recognizer: _privacyTap),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        AuthErrorText(_agreeError),
        const SizedBox(height: ChummeSpace.s4),
        SizedBox(
          width: double.infinity,
          child: ChummeButton(
            label: _busy ? 'Creating Account...' : 'Register',
            size: ChummeButtonSize.lg,
            loading: _busy,
            semanticLabel: _busy ? 'Creating your account, please wait' : 'Create account',
            onPressed: _valid ? _register : null,
          ),
        ),
        const SizedBox(height: ChummeSpace.s4),
        AuthLinkRow(
          prompt: 'Already have an account? ',
          action: 'Sign In',
          onTap: () => context.canPop() ? context.pop() : context.go(Routes.login),
        ),
      ],
    );
  }
}
