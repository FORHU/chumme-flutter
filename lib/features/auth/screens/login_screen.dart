import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/auth/auth_api.dart';
import '../../../core/auth/auth_session.dart';
import '../../../ds/widgets/chumme_button.dart';

/// Minimal working login so the core can be tested end to end.
///
/// Day 4 rebuilds this to match RN `app/(auth)/login.tsx`: design-system
/// widgets, field-level errors, links to signup / forgot password, and routing
/// to verify-email on [LoginNeedsVerification]. The login logic itself
/// (AuthApi.login → AuthSession.signIn) stays as is.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref.read(authApiProvider).login(_email.text.trim(), _password.text);
      switch (result) {
        case LoginSuccess(:final tokens):
          // The router redirects to /home once the session is Authenticated.
          await ref.read(authSessionProvider.notifier).signIn(tokens);
        case LoginNeedsVerification(:final email):
          _error = 'Email ${email ?? ''} is not verified yet (verify screen comes on Day 4).';
        case LoginRejected(:final message):
          _error = message ?? 'Invalid email or password';
      }
    } on ApiException catch (e) {
      _error = '${e.message}\n${e.url ?? ''}';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 48),
            Text('Chumme', style: Theme.of(context).textTheme.displaySmall),
            const SizedBox(height: 32),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              obscureText: true,
              autofillHints: const [AutofillHints.password],
              decoration: const InputDecoration(labelText: 'Password'),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 16),
            if (_error != null)
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            const SizedBox(height: 16),
            ChummeButton(label: 'Log in', loading: _busy, onPressed: _submit),
            if (kDebugMode) ...[
              const SizedBox(height: 8),
              ChummeButton(
                label: 'Design system',
                variant: ChummeButtonVariant.ghost,
                onPressed: () => context.push(Routes.designSystem),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
