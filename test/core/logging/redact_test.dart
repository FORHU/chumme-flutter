import 'package:chumme/core/logging/redact.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

void main() {
  const jwt = 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.c2lnbmF0dXJl';

  test('masks bearer tokens and bare JWTs', () {
    expect(redactSecrets('Authorization: Bearer abc.def-123'), 'Authorization: Bearer [REDACTED]');
    expect(redactSecrets('got $jwt back'), 'got [REDACTED] back');
  });

  test('masks secret-named fields in query strings, JSON and Dart maps', () {
    expect(
      redactSecrets('wss://api.chumme.app/socket.io/?EIO=4&token=abc123&transport=websocket'),
      'wss://api.chumme.app/socket.io/?EIO=4&token=[REDACTED]&transport=websocket',
    );
    expect(
      redactSecrets('{"email":"a@b.c","password":"hunter2","otpCode":"123456"}'),
      '{"email":"a@b.c","password":"[REDACTED]","otpCode":"[REDACTED]"}',
    );
    expect(
      redactSecrets('{accessToken: abc, refresh_token: def, otp: 654321, name: Ana}'),
      '{accessToken: [REDACTED], refresh_token: [REDACTED], otp: [REDACTED], name: Ana}',
    );
  });

  test('masks a private room invite code and key password', () {
    expect(
      redactSecrets('Nothing opens chumme://collaboration/join-private-room?studioId=s1&code=K3Y9'),
      'Nothing opens chumme://collaboration/join-private-room?studioId=s1&code=[REDACTED]',
    );
    expect(
      redactSecrets('chumme://lyrics-recording?studioId=s1&keyPassword=pw'),
      'chumme://lyrics-recording?studioId=s1&keyPassword=[REDACTED]',
    );
  });

  test('leaves ordinary log lines alone', () {
    for (final line in [
      '[socket] No access token found',
      '[api] Token refresh error: 401',
      '[google] Sign-in failed (canceled)',
      '[auth] Force logout triggered by expired tokens.',
    ]) {
      expect(redactSecrets(line), line);
    }
  });

  test('is idempotent', () {
    const raw = 'token=abc Bearer xyz {"password":"p"} ?code=c $jwt';
    final once = redactSecrets(raw);
    expect(redactSecrets(once), once);
  });

  test('Sentry hooks scrub exception text and breadcrumbs', () {
    final event = SentryEvent(
      exceptions: [SentryException(type: 'SocketException', value: 'failed: ?token=abc')],
      message: SentryMessage('password: hunter2'),
    );
    scrubSentryEvent(event, Hint());
    expect(event.exceptions!.single.value, 'failed: ?token=[REDACTED]');
    expect(event.message!.formatted, 'password: [REDACTED]');

    final crumb = scrubBreadcrumb(
      Breadcrumb(message: 'GET', data: {'url': 'https://x/y?access_token=abc', 'status': 200}),
      Hint(),
    )!;
    expect(crumb.data, {'url': 'https://x/y?access_token=[REDACTED]', 'status': 200});
  });
}
