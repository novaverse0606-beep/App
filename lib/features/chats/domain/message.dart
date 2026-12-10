/// Tipos de mensaje soportados.
enum MessageType { text, image, file, voice, system }

/// Archivo adjunto (imagen, documento o nota de voz) guardado en Storage.
class MessageAttachment {
  const MessageAttachment({
    required this.url,
    required this.storagePath,
    required this.mimeType,
    required this.sizeBytes,
    this.name,
    this.width,
    this.height,
    this.durationMs,
    this.waveform = const [],
  });

  final String url;
  final String storagePath;
  final String mimeType;
  final int sizeBytes;
  final String? name;
  final int? width;
  final int? height;

  /// Duración (audio).
  final int? durationMs;

  /// Amplitudes normalizadas 0..1 para dibujar la onda de la nota de voz.
  final List<double> waveform;

  Duration? get duration =>
      durationMs == null ? null : Duration(milliseconds: durationMs!);
}

/// Referencia al mensaje (o historia) al que se responde.
class ReplyReference {
  const ReplyReference({
    required this.messageId,
    required this.senderId,
    required this.preview,
    required this.type,
    this.storyId,
  });

  final String messageId;
  final String senderId;
  final String preview;
  final MessageType type;

  /// Presente cuando es una respuesta privada a una historia.
  final String? storyId;
}

/// Origen de un mensaje reenviado.
class ForwardReference {
  const ForwardReference({
    required this.chatId,
    required this.messageId,
    required this.senderId,
  });

  final String chatId;
  final String messageId;
  final String senderId;
}

enum TranscriptStatus { pending, done, failed }

/// Transcripción de una nota de voz (AI_CORE).
class Transcript {
  const Transcript({required this.status, this.text, this.language});

  final TranscriptStatus status;
  final String? text;
  final String? language;
}

/// Mensaje de un chat (`chats/{chatId}/messages/{id}`).
class Message {
  const Message({
    required this.id,
    required this.chatId,
    required this.senderId,
    required this.type,
    this.text,
    this.attachment,
    this.replyTo,
    this.forwardedFrom,
    this.reactions = const {},
    this.createdAt,
    this.editedAt,
    this.deletedForAll = false,
    this.deletedFor = const [],
    this.transcript,
    this.encryption = 'none',
    this.isPending = false,
  });

  final String id;
  final String chatId;
  final String senderId;
  final MessageType type;
  final String? text;
  final MessageAttachment? attachment;
  final ReplyReference? replyTo;
  final ForwardReference? forwardedFrom;

  /// uid → emoji (una reacción por usuario).
  final Map<String, String> reactions;

  /// `null` mientras el `serverTimestamp` no se confirmó.
  final DateTime? createdAt;
  final DateTime? editedAt;
  final bool deletedForAll;
  final List<String> deletedFor;
  final Transcript? transcript;

  /// Esquema de cifrado del contenido (ver `MessageCipher`).
  final String encryption;

  /// Escritura local aún no confirmada por el servidor.
  final bool isPending;

  bool get isEdited => editedAt != null;

  bool isVisibleTo(String uid) => !deletedFor.contains(uid);

  bool canEdit(String uid) =>
      senderId == uid && type == MessageType.text && !deletedForAll;

  /// Reacciones agrupadas: emoji → cantidad, ordenadas por frecuencia.
  List<MapEntry<String, int>> get reactionSummary {
    final counts = <String, int>{};
    for (final emoji in reactions.values) {
      counts[emoji] = (counts[emoji] ?? 0) + 1;
    }
    return counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  }

  /// Texto corto para listas, respuestas y notificaciones.
  String get preview => deletedForAll
      ? 'Mensaje eliminado'
      : messagePreview(
          type,
          text,
          fileName: attachment?.name,
          duration: attachment?.duration,
        );
}

/// Vista previa de un mensaje por tipo (lista de chats, respuestas, avisos).
String messagePreview(
  MessageType type,
  String? text, {
  String? fileName,
  Duration? duration,
}) {
  String truncate(String value, [int max = 80]) {
    final oneLine = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    return oneLine.length <= max
        ? oneLine
        : '${oneLine.substring(0, max - 1)}…';
  }

  final hasText = text != null && text.trim().isNotEmpty;
  return switch (type) {
    MessageType.text || MessageType.system => truncate(text ?? ''),
    MessageType.image => hasText ? '📷 ${truncate(text)}' : '📷 Foto',
    MessageType.file => '📎 ${fileName ?? 'Archivo'}',
    MessageType.voice =>
      duration == null || duration == Duration.zero
          ? '🎤 Mensaje de voz'
          : '🎤 Mensaje de voz (${duration.inMinutes}:'
                '${(duration.inSeconds % 60).toString().padLeft(2, '0')})',
  };
}

/// Datos de un mensaje que el usuario está por enviar.
class OutgoingMessage {
  const OutgoingMessage({
    required this.chatId,
    required this.type,
    this.text,
    this.attachment,
    this.replyTo,
    this.forwardedFrom,
  });

  final String chatId;
  final MessageType type;
  final String? text;
  final MessageAttachment? attachment;
  final ReplyReference? replyTo;
  final ForwardReference? forwardedFrom;

  String get preview => messagePreview(
    type,
    text,
    fileName: attachment?.name,
    duration: attachment?.duration,
  );
}
