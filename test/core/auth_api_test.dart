import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/core/api/json.dart';
import 'package:chumme/core/auth/auth_api.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AuthApi.parseLoginBody', () {
    const user = {'id': 'u1', 'email': 'a@b.c', 'username': 'ab', 'name': 'A B'};

    test('bare session body is a success', () {
      final result = AuthApi.parseLoginBody({
        'accessToken': 'at',
        'refreshToken': 'rt',
        'user': user,
      });
      expect(result, isA<LoginSuccess>());
      final tokens = (result as LoginSuccess).tokens;
      expect(tokens.accessToken, 'at');
      expect(tokens.refreshToken, 'rt');
      expect(tokens.user?.username, 'ab');
    });

    test('session wrapped in { data } is a success', () {
      final result = AuthApi.parseLoginBody({
        'data': {'accessToken': 'at', 'user': user},
      });
      expect(result, isA<LoginSuccess>());
    });

    test('2xx body without a token is NOT a session', () {
      final result = AuthApi.parseLoginBody({'message': 'ok', 'user': user});
      expect(result, isA<LoginRejected>());
    });

    test('requiresVerification returns the email', () {
      final result = AuthApi.parseLoginBody({
        'requiresVerification': true,
        'user': {'email': 'x@y.z'},
      });
      expect(result, isA<LoginNeedsVerification>());
      expect((result as LoginNeedsVerification).email, 'x@y.z');
    });

    test('Nest validation error uses the first message', () {
      final result = AuthApi.parseLoginBody({
        'statusCode': 400,
        'message': ['email must be an email', 'password too short'],
      });
      expect((result as LoginRejected).message, 'email must be an email');
    });
  });

  group('json helpers', () {
    test('unwrapList accepts bare and wrapped lists', () {
      expect(
        unwrapList([
          {'a': 1},
        ]),
        hasLength(1),
      );
      expect(
        unwrapList({
          'data': [
            {'a': 1},
          ],
        }),
        hasLength(1),
      );
      expect(unwrapList({'data': 'nope'}), isEmpty);
    });

    test('errorEnvelopeMessage spots 2xx error envelopes', () {
      expect(errorEnvelopeMessage({'success': false, 'message': 'Nope'}), 'Nope');
      expect(errorEnvelopeMessage({'data': {}}), isNull);
    });

    test('ApiException.serverMessage falls back to error', () {
      expect(ApiException.serverMessage({'error': 'Unauthorized'}), 'Unauthorized');
      expect(ApiException.serverMessage('plain text'), isNull);
    });
  });
}
