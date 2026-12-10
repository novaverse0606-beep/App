import '../../features/chats/domain/message.dart';
import '../../features/chats/domain/chat.dart';
import '../domain/ai_settings.dart';

/// Motivo por el que un mensaje no puede usarse para aprender.
enum LearningDenial {
  aiDisabled,
  learningDisabled,
  notAMember,
  chatNotAuthorized,
  othersMessagesExcluded,
  deleted,
  unsupportedType,
  encrypted,
}

/// Puerta de privacidad de AI_CORE. Es la ÚNICA vía para decidir si un
/// mensaje entra en la memoria de [ownerUid]. Pura y testeable.
abstract final class LearningPolicy {
  /// `null` = permitido; si no, el motivo de la denegación.
  static LearningDenial? evaluate({
    required String ownerUid,
    required AiSettings settings,
    required Chat chat,
    required Message message,
  }) {
    if (!settings.enabled) return LearningDenial.aiDisabled;
    if (!settings.learningEnabled) return LearningDenial.learningDisabled;
    // Nunca aprender de conversaciones en las que el usuario no participa.
    if (!chat.members.contains(ownerUid)) return LearningDenial.notAMember;
    if (!settings.authorizedChatIds.contains(chat.id)) {
      return LearningDenial.chatNotAuthorized;
    }
    if (message.senderId != ownerUid && !settings.includeOthersMessages) {
      return LearningDenial.othersMessagesExcluded;
    }
    if (message.deletedForAll || !message.isVisibleTo(ownerUid)) {
      return LearningDenial.deleted;
    }
    final hasText = switch (message.type) {
      MessageType.text => (message.text ?? '').trim().isNotEmpty,
      MessageType.voice => (message.transcript?.text ?? '').trim().isNotEmpty,
      MessageType.image || MessageType.file || MessageType.system => false,
    };
    if (!hasText) return LearningDenial.unsupportedType;
    // Con E2EE el contenido solo se procesa descifrado en el dispositivo.
    if (message.encryption != 'none') return LearningDenial.encrypted;
    return null;
  }

  static bool canLearn({
    required String ownerUid,
    required AiSettings settings,
    required Chat chat,
    required Message message,
  }) =>
      evaluate(
          ownerUid: ownerUid,
          settings: settings,
          chat: chat,
          message: message) ==
      null;
}
