import '../../../core/api/json.dart';

/// The answer to `POST /api/v1/room-messages/:id/translate`. RN
/// `MessageTranslation` in `services/api/translation.service.ts`.
class MessageTranslation {
  const MessageTranslation({
    required this.messageId,
    required this.targetLanguage,
    required this.translation,
    this.sourceLanguage,
    this.sameLanguage = false,
  });

  factory MessageTranslation.fromJson(Json json) => MessageTranslation(
    messageId: json['messageId']?.toString() ?? '',
    targetLanguage: json['targetLanguage'] as String? ?? '',
    translation: json['translation'] as String? ?? '',
    sourceLanguage: json['sourceLanguage'] as String?,
    sameLanguage: json['sameLanguage'] == true,
  );

  final String messageId;

  /// Normalised by the server: `en-US` comes back as `en`.
  final String targetLanguage;
  final String translation;

  /// English name of the detected language, e.g. "Korean".
  final String? sourceLanguage;

  /// Already in the reader's language; [translation] is then the original.
  final bool sameLanguage;
}
