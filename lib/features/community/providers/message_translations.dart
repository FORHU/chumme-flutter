import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/api/error_message.dart';
import '../data/community_repository.dart';
import '../data/message_translation.dart';
import 'chat_language_provider.dart';

/// Where "Translate" under one message stands. No entry means not asked yet.
sealed class TranslationState {
  const TranslationState();
}

class TranslationLoading extends TranslationState {
  const TranslationLoading();
}

class TranslationShown extends TranslationState {
  const TranslationShown(this.result);
  final MessageTranslation result;
}

/// Fetched, then hidden by the reader. Showing it again needs no request.
class TranslationHidden extends TranslationState {
  const TranslationHidden(this.result);
  final MessageTranslation result;
}

class TranslationFailed extends TranslationState {
  const TranslationFailed(this.message);
  final String message;
}

/// Translations by message id, for the rooms on screen. RN keeps this in each
/// row's state; here it outlives the row, so a translated message scrolled
/// off and back is still translated.
///
/// Nothing is requested until a tap: most messages are never translated, and
/// each one costs a round trip. Everything resets when the reader picks
/// another language, since what's held is in the old one.
final messageTranslationsProvider =
    NotifierProvider.autoDispose<MessageTranslations, Map<String, TranslationState>>(
      MessageTranslations.new,
    );

class MessageTranslations extends Notifier<Map<String, TranslationState>> {
  @override
  Map<String, TranslationState> build() {
    ref.listen(chatLanguageProvider, (_, _) => state = const {});
    return const {};
  }

  Future<void> translate(String messageId) async {
    if (state[messageId] is TranslationLoading) return;
    final language = ref.read(chatLanguageProvider);
    _set(messageId, const TranslationLoading());
    try {
      final result = await ref
          .read(communityRepositoryProvider)
          .translateMessage(messageId, language);
      if (_stale(language)) return;
      _set(messageId, TranslationShown(result));
    } on ApiException catch (e) {
      if (_stale(language)) return;
      _set(messageId, TranslationFailed(errorMessage(e)));
    }
  }

  void hide(String messageId) {
    if (state[messageId] case TranslationShown(:final result)) {
      _set(messageId, TranslationHidden(result));
    }
  }

  void show(String messageId) {
    if (state[messageId] case TranslationHidden(:final result)) {
      _set(messageId, TranslationShown(result));
    }
  }

  /// The language changed (or the room closed) while the request was out.
  bool _stale(String language) => !ref.mounted || ref.read(chatLanguageProvider) != language;

  void _set(String messageId, TranslationState value) => state = {...state, messageId: value};
}
