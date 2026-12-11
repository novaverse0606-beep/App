import '../../features/chats/domain/chat.dart';

/// Eventos que las features notifican a AI_CORE. AI_CORE decide (según el
/// consentimiento) si hace algo con ellos; las features no lo saben.
sealed class AiEvent {
  const AiEvent(this.ownerUid);

  /// Usuario en cuyo dispositivo/cuenta ocurre el evento.
  final String ownerUid;
}

/// Llegó un mensaje nuevo (visto en la lista de chats) a un chat de
/// [ownerUid]. El contenido lo lee el servidor al aprender, aplicando la
/// política de privacidad.
class MessageObserved extends AiEvent {
  const MessageObserved(
    super.ownerUid, {
    required this.chat,
    required this.lastMessage,
  });

  final Chat chat;
  final LastMessage lastMessage;
}

abstract interface class AiEventSink {
  void add(AiEvent event);
}
