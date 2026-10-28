import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/core/api/error_message.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

ApiException failed(int status, [Object? body]) => ApiException.fromDio(
  DioException(
    requestOptions: RequestOptions(path: '/x'),
    type: DioExceptionType.badResponse,
    response: Response(
      requestOptions: RequestOptions(path: '/x'),
      statusCode: status,
      data: body,
    ),
  ),
);

void main() {
  test('the server’s own message wins, as in RN', () {
    expect(
      errorMessage(failed(409, {'message': 'Username already taken'})),
      'Username already taken',
    );
    expect(
      errorMessage(
        failed(400, {
          'message': ['email must be an email'],
        }),
      ),
      'email must be an email',
    );
  });

  test('no message: 401, 403, 404 and 409 say what happened', () {
    expect(errorMessage(failed(401)), 'Your session has ended. Please sign in again.');
    expect(errorMessage(failed(403)), 'You don’t have permission to do that.');
    expect(errorMessage(failed(404)), 'That couldn’t be found. It may have been removed.');
    expect(errorMessage(failed(409)), 'That changed in the meantime. Refresh and try again.');
    expect(errorMessage(failed(422), fallback: 'Could not save.'), 'Could not save.');
  });

  test('a server crash reads plainly, unless it explains itself', () {
    const crash = 'Something went wrong on our side. Please try again in a moment.';
    expect(errorMessage(failed(500)), crash);
    expect(errorMessage(failed(500, {'message': 'Internal server error'})), crash);
    expect(errorMessage(failed(503, {'message': 'Studio not found'})), 'Studio not found');
  });

  test('no connection keeps RN’s lines', () {
    final offline = ApiException.fromDio(
      DioException(
        requestOptions: RequestOptions(path: '/x'),
        type: DioExceptionType.connectionError,
      ),
    );
    expect(errorMessage(offline), 'Could not reach the server — check your connection');
  });

  test('anything else gets the fallback', () {
    expect(
      errorMessage(StateError('boom'), fallback: 'Could not load songs.'),
      'Could not load songs.',
    );
    expect(errorMessage(null), 'Something went wrong. Please try again.');
  });
}
