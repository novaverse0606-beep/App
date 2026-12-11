import '../../core/errors/result.dart';

enum AiRole { user, assistant }

/// Turno de la conversación con el asistente.
class AiMessage {
  const AiMessage.user(this.content) : role = AiRole.user;
  const AiMessage.assistant(this.content) : role = AiRole.assistant;

  final AiRole role;
  final String content;
}

class AssistantReply {
  const AssistantReply({required this.answer, this.memoryIds = const []});

  final String answer;

  /// Recuerdos que se usaron como contexto (para mostrarlos).
  final List<String> memoryIds;
}

class LearnResult {
  const LearnResult({required this.added, required this.processed});

  final int added;
  final int processed;
}

/// Puerta de entrada a la IA. La implementación actual llama a Cloud
/// Functions (las claves de los proveedores nunca están en la app); un
/// modelo local en el dispositivo implementaría este mismo contrato.
/// El servidor vuelve a comprobar el consentimiento en cada llamada.
abstract interface class AiGateway {
  Future<Result<AssistantReply>> ask(
    String question, {
    List<AiMessage> history = const [],
  });

  /// Guarda un recuerdo escrito por el usuario.
  Future<Result<void>> remember(String text);

  /// Aprende de los mensajes nuevos de un chat autorizado.
  Future<Result<LearnResult>> learn(String chatId);

  /// Transcribe una nota de voz; el texto queda en el mensaje.
  Future<Result<String>> transcribe({
    required String chatId,
    required String messageId,
  });
}
