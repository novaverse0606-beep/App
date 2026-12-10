import '../../features/chats/domain/chat.dart';
import '../../features/chats/domain/message.dart';

/// Eventos que las features notifican a AI_CORE. AI_CORE decide (según el
/// consentimiento) si hace algo con ellos; las features no lo saben.
sealed class AiEvent {
  const AiEvent(this.ownerUid);

  /// Usuario en cuyo dispositivo/cuenta ocurre el evento.
  final String ownerUid;
}

/// Un mensaje fue enviado o recibido por [ownerUid].
class MessageObserved extends AiEvent {
  const MessageObserved(
    super.ownerUid, {
    required this.chat,
    required this.message,
  });

  final Chat chat;
  final Message message;
}

/// Llegó o se envió una nota de voz que podría transcribirse.
class VoiceMessageObserved extends AiEvent {
  const VoiceMessageObserved(
    super.ownerUid, {
    required this.chat,
    required this.message,
  });

  final Chat chat;
  final Message message;
}

abstract interface class AiEventSink {
  void add(AiEvent event);
}
