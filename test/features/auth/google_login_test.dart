import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/core/auth/auth_api.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/core/auth/google_sign_in_service.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/auth/screens/login_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeGoogle implements GoogleSignInService {
  FakeGoogle(this.outcome, {this.available = true});

  GoogleSignInOutcome outcome;
  final bool available;
  int taps = 0;

  @override
  bool get isAvailable => available;

  @override
  Future<GoogleSignInOutcome> signIn() async {
    taps++;
    return outcome;
  }
}

class FakeAuthApi extends AuthApi {
  FakeAuthApi(this.result) : super(Dio());

  LoginResult result;
  Object? error;
  final idTokens = <String>[];

  @override
  Future<LoginResult> loginWithGoogle(String idToken) async {
    idTokens.add(idToken);
    final e = error;
    if (e != null) throw e;
    return result;
  }
}

class RecordingSession extends AuthSession {
  final signedIn = <AuthTokens>[];

  @override
  AuthState build() => const Unauthenticated();

  @override
  Future<void> signIn(AuthTokens tokens) async => signedIn.add(tokens);
}

void main() {
  late FakeGoogle google;
  late FakeAuthApi api;
  late RecordingSession session;

  Future<void> pumpLogin(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          googleSignInServiceProvider.overrideWithValue(google),
          authApiProvider.overrideWithValue(api),
          authSessionProvider.overrideWith(() => session),
        ],
        child: MaterialApp(theme: buildChummeTheme(), home: const LoginScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> tapGoogle(WidgetTester tester) async {
    await tester.tap(find.text('Continue with Google'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  setUp(() {
    google = FakeGoogle(const GoogleSignInToken('id-token'));
    api = FakeAuthApi(const LoginSuccess(AuthTokens(accessToken: 'at', refreshToken: 'rt')));
    session = RecordingSession();
  });

  testWidgets('the button is hidden when Google Sign-In is not configured', (tester) async {
    google = FakeGoogle(const GoogleSignInCancelled(), available: false);
    await pumpLogin(tester);

    expect(find.text('Continue with Google'), findsNothing);
    expect(find.text('Or continue with'), findsNothing);
  });

  testWidgets('a picked account is exchanged for a session', (tester) async {
    await pumpLogin(tester);
    await tapGoogle(tester);

    expect(api.idTokens, ['id-token']);
    expect(session.signedIn.single.accessToken, 'at');
  });

  testWidgets('backing out of the picker does nothing and shows no error', (tester) async {
    google = FakeGoogle(const GoogleSignInCancelled());
    await pumpLogin(tester);
    await tapGoogle(tester);

    expect(google.taps, 1);
    expect(api.idTokens, isEmpty);
    expect(find.byType(AlertDialog), findsNothing);
    // Back to idle: the user can try again.
    expect(find.text('Continue with Google'), findsOneWidget);
  });

  testWidgets('a Google failure is shown and the API is not called', (tester) async {
    google = FakeGoogle(const GoogleSignInFailed('Could not get authentication token'));
    await pumpLogin(tester);
    await tapGoogle(tester);

    expect(find.text('Could not get authentication token'), findsOneWidget);
    expect(api.idTokens, isEmpty);
    expect(session.signedIn, isEmpty);
  });

  testWidgets('a server rejection shows its message', (tester) async {
    api.result = const LoginRejected('Account suspended');
    await pumpLogin(tester);
    await tapGoogle(tester);

    expect(find.text('Account suspended'), findsOneWidget);
    expect(session.signedIn, isEmpty);
  });

  testWidgets('a rejection without a message falls back to a default', (tester) async {
    api.result = const LoginRejected(null);
    await pumpLogin(tester);
    await tapGoogle(tester);

    expect(find.text('Failed to sign in with Google'), findsOneWidget);
  });

  testWidgets('an unverified account without an email asks to verify', (tester) async {
    api.result = const LoginNeedsVerification(null);
    await pumpLogin(tester);
    await tapGoogle(tester);

    expect(find.text('Please verify your email before signing in.'), findsOneWidget);
    expect(session.signedIn, isEmpty);
  });

  testWidgets('a network error is shown', (tester) async {
    api.error = ApiException(message: 'Could not reach the server', kind: ApiErrorKind.network);
    await pumpLogin(tester);
    await tapGoogle(tester);

    expect(find.text('Could not reach the server'), findsOneWidget);
  });
}
