import 'package:sentry_flutter/sentry_flutter.dart';

/// Masks credentials in text bound for the console or Sentry: bearer tokens,
/// JWTs, the values of secret-named fields (`accessToken=…`, `"password": "…"`,
/// `{otp: 123456}`) and a private room's `?code=` invite.
///
/// Safe to run twice: [Log] redacts, then the Sentry hooks below see the
/// same text again.
String redactSecrets(String text) => text
    .replaceAllMapped(_bearer, (m) => '${m[1]} $_mask')
    .replaceAll(_jwt, _mask)
    .replaceAllMapped(_jsonField, (m) => '${m[1]}"$_mask"')
    .replaceAllMapped(_field, (m) => '${m[1]}$_mask')
    .replaceAllMapped(_inviteCode, (m) => '${m[1]}$_mask')
    .replaceAllMapped(_communityInvite, (m) => '${m[1]}$_mask');

const _mask = '[REDACTED]';
const _secretKey = r'[\w-]*(?:token|password|passwd|secret|otp|api[_-]?key)[\w-]*';

final _bearer = RegExp(r'\b(Bearer)\s+[\w\-.~+/]+=*', caseSensitive: false);
final _jwt = RegExp(r'\beyJ[\w-]+\.[\w-]+\.[\w-]*');
// "accessToken": "…" in JSON.
final _jsonField = RegExp('("$_secretKey"\\s*:\\s*)"[^"]*"', caseSensitive: false);
// accessToken=… in a query string, accessToken: … in a Dart map's toString.
final _field = RegExp(
  '($_secretKey\\s*[=:]\\s*)(?!\\[REDACTED\\])[^\\s&#,;}\\]"\']+',
  caseSensitive: false,
);
// `code` alone is too common a word; only the invite link's query is a secret.
final _inviteCode = RegExp(r'([?&]code=)[^&#\s]+');
final _communityInvite = RegExp(
  r'((?:circle-invite|/community/(?:join|invites))/)[A-Za-z0-9_-]{43}',
);

/// [SentryOptions.beforeSend]: redacts what [Log] can't reach, such as the
/// text of a captured exception (a socket error carries its `?token=` URL).
SentryEvent scrubSentryEvent(SentryEvent event, Hint hint) {
  for (final exception in event.exceptions ?? const <SentryException>[]) {
    final value = exception.value;
    if (value != null) exception.value = redactSecrets(value);
  }
  final message = event.message;
  if (message != null) message.formatted = redactSecrets(message.formatted);
  return event;
}

/// [SentryOptions.beforeBreadcrumb]: covers breadcrumbs that don't come from
/// [Log], such as navigation and HTTP ones carrying a URL.
Breadcrumb? scrubBreadcrumb(Breadcrumb? crumb, Hint hint) {
  if (crumb == null) return null;
  final message = crumb.message;
  if (message != null) crumb.message = redactSecrets(message);
  crumb.data = crumb.data?.map((k, v) => MapEntry(k, v is String ? redactSecrets(v) : v));
  return crumb;
}
