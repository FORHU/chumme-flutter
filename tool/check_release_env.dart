/// Fails when a release build's config holds a key that must not ship inside
/// the app. Run it on the file a release build passes to
/// `--dart-define-from-file`, before building:
///
///     dart run tool/check_release_env.dart env/prod.json
///
/// With no file it checks this process's environment, as CI does.
library;

import 'dart:convert';
import 'dart:io';

/// Keys anyone can read back out of an installed app. ElevenLabs bills per
/// call, so its key lives only on the API server; the app no longer reads it,
/// and this keeps it from creeping back into a release config.
const releaseForbiddenKeys = ['ELEVENLABS_API_KEY'];

/// The forbidden keys [config] sets to something other than blank.
List<String> leakedKeys(Map<String, Object?> config) => [
  for (final key in releaseForbiddenKeys)
    if ((config[key]?.toString() ?? '').trim().isNotEmpty) key,
];

void main(List<String> args) {
  final source = args.isEmpty ? 'the environment' : args.first;
  final Map<String, Object?> config = args.isEmpty
      ? Platform.environment
      : jsonDecode(File(args.first).readAsStringSync()) as Map<String, Object?>;

  final leaked = leakedKeys(config);
  if (leaked.isEmpty) {
    stdout.writeln('No release-forbidden keys in $source.');
    return;
  }
  stderr.writeln(
    '${leaked.join(', ')} is set in $source. It would ship inside the app, '
    'where anyone can read it; leave it empty for release builds.',
  );
  exitCode = 1;
}
