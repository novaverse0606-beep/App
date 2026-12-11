/// Consentimiento y preferencias de IA de un usuario
/// (`users/{uid}/private/ai`). Todo desactivado por defecto.
class AiSettings {
  const AiSettings({
    this.enabled = false,
    this.learningEnabled = false,
    this.transcriptionEnabled = false,
    this.authorizedChatIds = const {},
    this.includeOthersMessages = false,
  });

  static const disabled = AiSettings();

  /// Interruptor general del asistente.
  final bool enabled;

  /// Permite crear memorias a partir de conversaciones autorizadas.
  final bool learningEnabled;

  /// Transcribir notas de voz.
  final bool transcriptionEnabled;

  /// Chats que el usuario autorizó explícitamente para análisis/memoria.
  final Set<String> authorizedChatIds;

  /// Si es `false` (por defecto) solo se aprende de los mensajes propios.
  final bool includeOthersMessages;

  bool get canTranscribe => enabled && transcriptionEnabled;

  /// `true` si el asistente puede aprender de [chatId].
  bool learnsFrom(String chatId) =>
      enabled && learningEnabled && authorizedChatIds.contains(chatId);

  AiSettings copyWith({
    bool? enabled,
    bool? learningEnabled,
    bool? transcriptionEnabled,
    Set<String>? authorizedChatIds,
    bool? includeOthersMessages,
  }) => AiSettings(
    enabled: enabled ?? this.enabled,
    learningEnabled: learningEnabled ?? this.learningEnabled,
    transcriptionEnabled: transcriptionEnabled ?? this.transcriptionEnabled,
    authorizedChatIds: authorizedChatIds ?? this.authorizedChatIds,
    includeOthersMessages: includeOthersMessages ?? this.includeOthersMessages,
  );
}
