import 'dart:async';

import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_api.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/core/storage/token_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _me = AppUser(id: 'me', email: 'mina@x.y', username: 'mina', name: 'Mina Park');

class _MemoryStorage extends Fake implements TokenStorage {
  bool cleared = false;

  @override
  Future<String?> readAccessToken() async => cleared ? null : 'access';

  @override
  Future<String?> readRefreshToken() async => cleared ? null : 'refresh';

  @override
  Future<Map<String, dynamic>?> readUser() async => cleared ? null : _me.toJson();

  @override
  Future<void> writeUser(Map<String, dynamic> user) async {}

  @override
  Future<void> clear() async => cleared = true;
}

class _FakeAuthApi extends Fake implements AuthApi {
  _FakeAuthApi(this.onLogout);

  final Future<void> Function() onLogout;
  final revoked = <String>[];

  @override
  Future<AppUser> me() async => _me;

  @override
  Future<void> logout(String refreshToken) {
    revoked.add(refreshToken);
    return onLogout();
  }
}

/// Wired to the session the way push is: listens to it, and has a task to run
/// before sign-out.
Provider<void> _listener(Future<void> Function() task) => Provider<void>((ref) {
  ref
    ..onDispose(ref.read(authSessionProvider.notifier).addBeforeSignOut(task))
    ..listen(authSessionProvider, (_, _) {});
});

void main() {
  late _MemoryStorage storage;
  late _FakeAuthApi api;

  /// The real [AuthSession], restored and signed in.
  Future<ProviderContainer> signedIn({Future<void> Function()? onLogout}) async {
    storage = _MemoryStorage();
    api = _FakeAuthApi(onLogout ?? () async {});
    final container = ProviderContainer(
      overrides: [
        tokenStorageProvider.overrideWithValue(storage),
        authApiProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);
    container.read(authSessionProvider);
    await pumpEventQueue();
    expect(container.read(authSessionProvider), isA<Authenticated>());
    return container;
  }

  void expectSignedOut(ProviderContainer container) {
    expect(container.read(authSessionProvider), isA<Unauthenticated>());
    expect(storage.cleared, isTrue);
  }

  test('a service that listens to the session runs its task, then signs out', () async {
    final container = await signedIn();
    final seen = <bool>[];
    container.listen(
      _listener(() async {
        seen.add(container.read(authSessionProvider) is Authenticated && !storage.cleared);
      }),
      (_, _) {},
    );

    await container.read(authSessionProvider.notifier).signOut();

    expect(seen, [true], reason: 'ran once, while the session still worked');
    expect(api.revoked, ['refresh']);
    expectSignedOut(container);
  });

  test('a task that throws does not stop sign-out', () async {
    final container = await signedIn();
    container.listen(_listener(() async => throw StateError('push is down')), (_, _) {});

    await container.read(authSessionProvider.notifier).signOut();

    expect(api.revoked, ['refresh']);
    expectSignedOut(container);
  });

  test('a disposed service no longer runs its task', () async {
    final container = await signedIn();
    var runs = 0;
    final provider = _listener(() async => runs++);
    container
      ..listen(provider, (_, _) {})
      ..invalidate(provider)
      ..read(provider);

    await container.read(authSessionProvider.notifier).signOut();

    expect(runs, 1);
  });

  test('signs out when the server rejects the logout', () async {
    final container = await signedIn(
      onLogout: () async =>
          throw ApiException(message: 'nope', kind: ApiErrorKind.server, statusCode: 500),
    );
    await container.read(authSessionProvider.notifier).signOut();
    expectSignedOut(container);
  });

  testWidgets('signs out after a few seconds when the server never answers', (tester) async {
    final container = (await tester.runAsync(
      () => signedIn(onLogout: () => Completer<void>().future),
    ))!;
    final done = container.read(authSessionProvider.notifier).signOut();
    await tester.pump(const Duration(seconds: 6));
    await done;
    expectSignedOut(container);
  });
}
