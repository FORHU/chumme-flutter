import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'legal_text.dart';

/// The two published legal documents.
enum LegalDoc {
  terms('terms', 'Terms of Service', termsVersion, termsMarkdown),
  privacyPolicy('privacy-policy', 'Privacy Policy', privacyPolicyVersion, privacyPolicyMarkdown);

  const LegalDoc(this.id, this.title, this.version, this.markdown);

  /// Storage id, same as RN `LegalDocId`.
  final String id;
  final String title;

  /// Agreeing to an older version doesn't count: bumping it asks again.
  final String version;
  final String markdown;
}

/// When the user agreed, and to which version. RN `Acceptance`.
class LegalAcceptance {
  const LegalAcceptance({required this.version, required this.acceptedAt});

  final String version;
  final DateTime acceptedAt;
}

/// On-device only, as RN `modules/settings/legal/acceptance.ts`: chumme-api
/// has no consent endpoint, so this isn't an auditable record.
abstract interface class LegalAcceptanceStorage {
  Future<LegalAcceptance?> read(LegalDoc doc);
  Future<void> write(LegalDoc doc, LegalAcceptance acceptance);
}

/// `{ version, acceptedAt }` under RN's key.
class PrefsLegalAcceptanceStorage implements LegalAcceptanceStorage {
  final _prefs = SharedPreferencesAsync();

  static String _key(LegalDoc doc) => '@chumme/legal-acceptance/${doc.id}';

  @override
  Future<LegalAcceptance?> read(LegalDoc doc) async {
    final raw = await _prefs.getString(_key(doc));
    if (raw == null) return null;
    final saved = jsonDecode(raw);
    if (saved is! Map) return null;
    final at = DateTime.tryParse(saved['acceptedAt'] as String? ?? '');
    final version = saved['version'];
    if (at == null || version is! String) return null;
    return LegalAcceptance(version: version, acceptedAt: at);
  }

  @override
  Future<void> write(LegalDoc doc, LegalAcceptance acceptance) => _prefs.setString(
    _key(doc),
    jsonEncode({
      'version': acceptance.version,
      'acceptedAt': acceptance.acceptedAt.toUtc().toIso8601String(),
    }),
  );
}

final legalAcceptanceStorageProvider = Provider<LegalAcceptanceStorage>(
  (ref) => PrefsLegalAcceptanceStorage(),
);

/// The stored acceptance of a document, if any (of any version).
final legalAcceptanceProvider = AsyncNotifierProvider.autoDispose
    .family<LegalAcceptanceController, LegalAcceptance?, LegalDoc>(LegalAcceptanceController.new);

class LegalAcceptanceController extends AsyncNotifier<LegalAcceptance?> {
  LegalAcceptanceController(this.doc);

  final LegalDoc doc;

  @override
  Future<LegalAcceptance?> build() => ref.read(legalAcceptanceStorageProvider).read(doc);

  Future<void> agree() async {
    final acceptance = LegalAcceptance(version: doc.version, acceptedAt: DateTime.now());
    await ref.read(legalAcceptanceStorageProvider).write(doc, acceptance);
    if (ref.mounted) state = AsyncData(acceptance);
  }
}
