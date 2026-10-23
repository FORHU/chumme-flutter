import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// The installed build as "1.0.0 (1)": pubspec's version, or whatever
/// `--build-name` / `--build-number` overrode it with.
final appVersionProvider = FutureProvider<String>((ref) => loadAppVersion());

/// [appVersionProvider] outside Riverpod, for startup code like Sentry.
Future<String> loadAppVersion() async {
  final info = await PackageInfo.fromPlatform();
  return info.buildNumber.isEmpty ? info.version : '${info.version} (${info.buildNumber})';
}
