import 'api_exception.dart';

const _genericFallback = 'Something went wrong. Please try again.';

/// What to tell the user when [error] stopped what they were doing. Every
/// screen goes through here, so one kind of failure reads the same everywhere.
///
/// RN's wording, as `ApiError` in `api/errors.ts`: the server's own message
/// when it sent one ("That code is wrong", "Username already taken"), and
/// the connection and timeout lines when it couldn't be reached. On top of
/// RN: a server crash says so plainly instead of "Internal server error",
/// and a 401, 403, 404 or 409 with no message says what happened instead of
/// "Request failed with status 404". Anything that isn't an [ApiException]
/// gets [fallback], which should name the action ("Could not load songs.").
String errorMessage(Object? error, {String fallback = _genericFallback}) {
  if (error is! ApiException) return fallback;
  if (error.kind != ApiErrorKind.server) return error.message;

  final status = error.statusCode ?? 0;
  final said = error.message.trim();
  final generic = said.isEmpty || said.startsWith('Request failed') || _isGeneric(said);
  if (status >= 500 && generic) {
    return 'Something went wrong on our side. Please try again in a moment.';
  }
  if (!generic) return said;
  return switch (status) {
    401 => 'Your session has ended. Please sign in again.',
    403 => 'You don’t have permission to do that.',
    404 => 'That couldn’t be found. It may have been removed.',
    409 => 'That changed in the meantime. Refresh and try again.',
    _ => fallback,
  };
}

/// Nest's stock bodies, which say nothing to a user. ("Request failed …" is
/// [ApiException]'s own stand-in for a body with no message.)
bool _isGeneric(String message) => const {
  'internal server error',
  'bad gateway',
  'service unavailable',
  'gateway timeout',
}.contains(message.trim().toLowerCase());
