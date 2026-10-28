import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/api/error_message.dart';
import '../../../core/auth/auth_session.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/toast.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../../auth/data/auth_validation.dart';
import '../../auth/widgets/auth_widgets.dart';
import '../data/account_repository.dart';
import '../widgets/confirm_code_sheet.dart';
import '../widgets/settings_list.dart';

/// Security & Login, from Settings. Port of RN `app/security-login.tsx`:
/// change your email or username, and your password.
///
/// Email and password changes take a code sent by email; nothing changes
/// until it's entered (RN `useLoginFields`, `usePasswordChange`).
///
/// Change from RN: email and username save with a Save button that appears
/// once the value differs. RN saved when the field lost focus, so tapping
/// elsewhere could send a confirmation code without meaning to.
class SecurityLoginScreen extends StatelessWidget {
  const SecurityLoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(centerTitle: true, title: const Text('Security & Login')),
      body: ListView(
        padding: EdgeInsets.only(
          top: ChummeSpace.s2,
          bottom: MediaQuery.paddingOf(context).bottom + ChummeSpace.s8,
        ),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: const [
          SettingsSectionHeader('Login'),
          _LoginFields(),
          SettingsSeparator(),
          SettingsSectionHeader('Change password'),
          _ChangePassword(),
        ],
      ),
    );
  }
}

class _LoginFields extends ConsumerStatefulWidget {
  const _LoginFields();

  @override
  ConsumerState<_LoginFields> createState() => _LoginFieldsState();
}

class _LoginFieldsState extends ConsumerState<_LoginFields> {
  late final _email = TextEditingController(text: ref.read(currentUserProvider)?.email ?? '');
  late final _username = TextEditingController(text: ref.read(currentUserProvider)?.username ?? '');
  String _emailError = '';
  String _usernameError = '';
  bool _savingEmail = false;
  bool _savingUsername = false;

  @override
  void initState() {
    super.initState();
    _email.addListener(() => setState(() => _emailError = ''));
    _username.addListener(() => setState(() => _usernameError = ''));
  }

  @override
  void dispose() {
    _email.dispose();
    _username.dispose();
    super.dispose();
  }

  AccountRepository get _repo => ref.read(accountRepositoryProvider);

  /// Starts an email change; the account keeps its address until the code
  /// sent to the new one comes back.
  Future<void> _saveEmail() async {
    if (_savingEmail) return;
    final current = ref.read(currentUserProvider)?.email ?? '';
    final next = _email.text.trim();
    if (next == current) return;
    final invalid = validateEmail(next);
    if (invalid.isNotEmpty) return setState(() => _emailError = invalid);

    FocusScope.of(context).unfocus();
    setState(() => _savingEmail = true);
    String pending;
    try {
      pending = await _repo.requestEmailChange(next) ?? next;
    } on ApiException catch (e) {
      if (mounted) setState(() => _emailError = errorMessage(e));
      return;
    } finally {
      if (mounted) setState(() => _savingEmail = false);
    }
    if (!mounted) return;

    final confirmed = await showConfirmCodeSheet(
      context,
      title: 'Confirm your new email',
      message:
          'Your email hasn’t changed yet. $current is still your sign-in address. '
          'Enter the 6-digit code we sent to',
      sentTo: pending,
      confirmLabel: 'Confirm email',
      onConfirm: (code) async {
        await _repo.confirmEmailChange(code);
        await ref.read(authSessionProvider.notifier).refreshUser();
      },
      onResend: () async => _repo.requestEmailChange(pending),
    );
    if (!mounted) return;
    if (confirmed) {
      _email.text = ref.read(currentUserProvider)?.email ?? pending;
      _snack('Email changed');
    } else {
      // Abandoned: put the field back, and drop the staged change.
      _email.text = current;
      unawaited(_repo.cancelEmailChange());
    }
  }

  Future<void> _saveUsername() async {
    if (_savingUsername) return;
    final current = ref.read(currentUserProvider)?.username ?? '';
    final next = _username.text.trim();
    if (next == current) return;
    final invalid = validateUsername(next);
    if (invalid.isNotEmpty) return setState(() => _usernameError = invalid);

    FocusScope.of(context).unfocus();
    setState(() => _savingUsername = true);
    try {
      await _repo.updateUsername(next);
      await ref.read(authSessionProvider.notifier).refreshUser();
      if (mounted) _snack('Username changed');
    } on ApiException catch (e) {
      if (mounted) setState(() => _usernameError = errorMessage(e));
    } finally {
      if (mounted) setState(() => _savingUsername = false);
    }
  }

  void _snack(String text) => showChummeToast(context, text);

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s6),
      child: Column(
        children: [
          _EditableField(
            controller: _email,
            label: 'Email',
            icon: PhosphorIconsRegular.envelope,
            keyboardType: TextInputType.emailAddress,
            maxLength: AuthLimits.maxEmail,
            error: _emailError,
            saving: _savingEmail,
            changed: _email.text.trim() != (user?.email ?? ''),
            onSave: _saveEmail,
          ),
          const SizedBox(height: ChummeSpace.s3),
          _EditableField(
            controller: _username,
            label: 'Username',
            icon: PhosphorIconsRegular.at,
            maxLength: AuthLimits.maxUsername,
            error: _usernameError,
            saving: _savingUsername,
            changed: _username.text.trim() != (user?.username ?? ''),
            onSave: _saveUsername,
          ),
        ],
      ),
    );
  }
}

/// A labelled field whose Save button shows only once the value changed.
class _EditableField extends StatelessWidget {
  const _EditableField({
    required this.controller,
    required this.label,
    required this.icon,
    required this.error,
    required this.saving,
    required this.changed,
    required this.onSave,
    this.keyboardType,
    this.maxLength,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final String error;
  final bool saving;
  final bool changed;
  final VoidCallback onSave;
  final TextInputType? keyboardType;
  final int? maxLength;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      enabled: !saving,
      keyboardType: keyboardType,
      maxLength: maxLength,
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => onSave(),
      decoration: InputDecoration(
        labelText: label,
        counterText: '',
        prefixIcon: Icon(icon, size: 20),
        errorText: error.isEmpty ? null : error,
        errorMaxLines: 3,
        suffixIcon: saving
            ? const Padding(
                padding: EdgeInsets.all(14),
                child: SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            : changed
            ? TextButton(
                onPressed: onSave,
                child: Text('Save', semanticsLabel: 'Save $label'),
              )
            : null,
      ),
    );
  }
}

class _ChangePassword extends ConsumerStatefulWidget {
  const _ChangePassword();

  @override
  ConsumerState<_ChangePassword> createState() => _ChangePasswordState();
}

class _ChangePasswordState extends ConsumerState<_ChangePassword> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  String _error = '';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    for (final c in [_current, _next, _confirm]) {
      c.addListener(() => setState(() => _error = ''));
    }
  }

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  bool get _matches => _confirm.text.isNotEmpty && _confirm.text == _next.text;

  bool get _canUpdate =>
      _current.text.isNotEmpty && validatePassword(_next.text).isEmpty && _matches && !_saving;

  /// Step 1: the server checks the current password and emails a code.
  /// Step 2, in the sheet: the code sets the new password.
  Future<void> _update() async {
    if (_saving) return;
    if (!_canUpdate) return;
    if (_current.text == _next.text) {
      setState(() => _error = 'Your new password must be different from your current one.');
      return;
    }
    FocusScope.of(context).unfocus();
    final repo = ref.read(accountRepositoryProvider);
    final current = _current.text;
    final next = _next.text;

    setState(() => _saving = true);
    String sentTo;
    try {
      sentTo =
          await repo.requestPasswordChange(current) ??
          ref.read(currentUserProvider)?.email ??
          'your email';
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
      return;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (!mounted) return;

    final changed = await showConfirmCodeSheet(
      context,
      title: 'Confirm your password change',
      message: 'Your password hasn’t changed yet. Enter the 6-digit code we sent to',
      sentTo: sentTo,
      confirmLabel: 'Change password',
      onConfirm: (code) =>
          repo.confirmPasswordChange(currentPassword: current, otpCode: code, newPassword: next),
      onResend: () async => repo.requestPasswordChange(current),
    );
    if (!changed || !mounted) return;
    _current.clear();
    _next.clear();
    _confirm.clear();
    showChummeToast(context, 'Password changed. Your other devices were signed out.');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final error = Theme.of(context).colorScheme.error;
    final mint = ChummePalette.mint400;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s6),
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: ChummeSpace.s3),
              child: Text(
                'Confirm your current password, then choose a new one.',
                style: t.bodySmall?.copyWith(color: c.textMuted),
              ),
            ),
            AuthTextField(
              controller: _current,
              hint: 'Current password',
              icon: PhosphorIconsRegular.lock,
              password: true,
              maxLength: AuthLimits.maxPassword,
              autofillHints: const [AutofillHints.password],
            ),
            AuthTextField(
              controller: _next,
              hint: 'New password',
              icon: PhosphorIconsRegular.key,
              password: true,
              maxLength: AuthLimits.maxPassword,
              autofillHints: const [AutofillHints.newPassword],
            ),
            if (_next.text.isNotEmpty) _StrengthMeter(password: _next.text),
            PasswordChecklist(password: _next.text),
            AuthTextField(
              controller: _confirm,
              hint: 'Confirm new password',
              icon: PhosphorIconsRegular.key,
              password: true,
              maxLength: AuthLimits.maxPassword,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _update(),
            ),
            if (_confirm.text.isNotEmpty)
              Semantics(
                liveRegion: true,
                child: Padding(
                  padding: const EdgeInsets.only(left: ChummeSpace.s1, bottom: ChummeSpace.s3),
                  child: Row(
                    spacing: 6,
                    children: [
                      Icon(
                        _matches ? PhosphorIconsFill.checkCircle : PhosphorIconsFill.xCircle,
                        size: 15,
                        color: _matches ? mint : error,
                      ),
                      Text(
                        _matches ? 'Passwords match' : 'Passwords don’t match',
                        style: t.bodySmall?.copyWith(color: _matches ? mint : error),
                      ),
                    ],
                  ),
                ),
              ),
            if (_error.isNotEmpty)
              Semantics(
                liveRegion: true,
                child: Container(
                  margin: const EdgeInsets.only(bottom: ChummeSpace.s3),
                  padding: const EdgeInsets.all(ChummeSpace.s3),
                  decoration: BoxDecoration(
                    color: error.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(ChummeRadius.sm),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: ChummeSpace.s2,
                    children: [
                      Icon(PhosphorIconsRegular.warningCircle, size: 16, color: error),
                      Expanded(child: Text(_error, style: t.bodySmall)),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: ChummeSpace.s2),
            ChummeButton(
              label: 'Update password',
              size: ChummeButtonSize.lg,
              loading: _saving,
              onPressed: _canUpdate ? _update : null,
            ),
            Padding(
              padding: const EdgeInsets.only(top: ChummeSpace.s3),
              child: Text(
                'Changing your password signs out your other devices.',
                textAlign: TextAlign.center,
                style: t.bodySmall?.copyWith(fontSize: ChummeType.bodySm, color: c.textMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Weak / Good / Strong from the three rules met. RN `usePasswordChange`.
class _StrengthMeter extends StatelessWidget {
  const _StrengthMeter({required this.password});

  final String password;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final rules = passwordRules(password);
    final met = [rules.minLength, rules.number, rules.upperAndLower].where((ok) => ok).length;
    final (label, color) = switch (met) {
      <= 1 => ('Weak', Theme.of(context).colorScheme.error),
      2 => ('Good', ChummePalette.gold400),
      _ => ('Strong', ChummePalette.mint400),
    };
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 250);

    return Semantics(
      label: 'Password strength: $label',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(ChummeSpace.s1, 0, ChummeSpace.s1, ChummeSpace.s2),
        child: Row(
          spacing: ChummeSpace.s3,
          children: [
            Expanded(
              child: Container(
                height: 6,
                clipBehavior: Clip.antiAlias,
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(),
                  color: context.chumme.colors.glassSurfaceStrong,
                ),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: met / 3),
                  duration: duration,
                  builder: (context, v, _) => FractionallySizedBox(
                    alignment: AlignmentDirectional.centerStart,
                    widthFactor: v,
                    child: AnimatedContainer(duration: duration, color: color),
                  ),
                ),
              ),
            ),
            Text(label, style: t.labelMedium?.copyWith(color: color)),
          ],
        ),
      ),
    );
  }
}
