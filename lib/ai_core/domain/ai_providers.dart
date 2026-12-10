import '../../core/errors/result.dart';

/// Turno de conversación enviado a un modelo de lenguaje.
class AiMessage {
  const AiMessage.system(this.content) : role = AiRole.system;
  const AiMessage.user(this.content) : role = AiRole.user;
  const AiMessage.assistant(this.content) : role = AiRole.assistant;

  final AiRole role;
  final String content;
}

enum AiRole { system, user, assistant }

class AiRequest {
  const AiRequest({
    required this.messages,
    this.maxOutputTokens = 512,
    this.temperature = 0.4,
  });

  final List<AiMessage> messages;
  final int maxOutputTokens;
  final double temperature;
}

/// Modelo de lenguaje: local (en el dispositivo) o remoto (vía Cloud
/// Functions, para que las claves nunca estén en la app).
abstract interface class LanguageModelProvider {
  /// Identificador legible (p. ej. `remote:gateway`, `local:gemma`).
  String get id;

  /// `true` si la conversación sale del dispositivo.
  bool get isRemote;

  Future<bool> isAvailable();

  Future<Result<String>> generate(AiRequest request);
}

/// Embeddings para memoria y búsqueda semántica.
abstract interface class EmbeddingProvider {
  int get dimensions;

  Future<Result<List<List<double>>>> embed(List<String> texts);
}

class TranscriptionResult {
  const TranscriptionResult({required this.text, this.language});

  final String text;
  final String? language;
}

/// Voz → texto.
abstract interface class TranscriptionProvider {
  Future<Result<TranscriptionResult>> transcribe({
    required String chatId,
    required String messageId,
    String? languageHint,
  });
}
