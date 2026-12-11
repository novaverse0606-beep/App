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

/// Acciones registradas como mensajes de sistema en grupos y canales.
/// Los crea la Cloud Function `onChatWritten` (los clientes no pueden).
enum SystemAction {
  created,
  added,
  removed,
  left,
  joined,
  renamed,
  photoChanged,
  descriptionChanged,
  promoted,
  demoted,
}

/// Evento de sistema: [actorId] es quien hizo el cambio (el `senderId`).
class SystemEvent {
  const SystemEvent({
    required this.action,
    this.targets = const [],
    this.title,
  });

  final SystemAction action;

  /// Usuarios afectados (añadidos, expulsados, ascendidos…).
  final List<String> targets;

  /// Nuevo nombre (al crear o renombrar).
  final String? title;
}

/// Texto de un evento de sistema. [name] resuelve un uid a su nombre
/// visible; con [myUid] se usa la segunda persona ("Añadiste a Beto",
/// "Beto te añadió").
String describeSystemEvent(
  SystemEvent e,
  String actorId,
  String Function(String uid) name, {
  bool channel = false,
  String? myUid,
}) {
  final me = actorId == myUid;
  final actor = name(actorId);
  final kind = channel ? 'el canal' : 'el grupo';
  final others = [
    for (final t in e.targets)
      if (t != myUid) name(t),
  ];
  final includesMe = myUid != null && e.targets.contains(myUid);
  final onlyMe = includesMe && others.isEmpty;
  final objects = includesMe
      ? (others.isEmpty ? 'a ti' : 'a ${others.join(', ')} y a ti')
      : 'a ${_joinNames(others)}';
  final title = e.title ?? '';
  return switch (e.action) {
    SystemAction.created =>
      '${me ? 'Creaste' : '$actor creó'} $kind${title.isEmpty ? '' : ' «$title»'}',
    SystemAction.added =>
      me
          ? 'Añadiste $objects'
          : (onlyMe ? '$actor te añadió' : '$actor añadió $objects'),
    SystemAction.removed =>
      me
          ? 'Eliminaste $objects'
          : (onlyMe ? '$actor te eliminó' : '$actor eliminó $objects'),
    SystemAction.left => me ? 'Saliste' : '$actor salió',
    SystemAction.joined => me ? 'Te uniste' : '$actor se unió',
    SystemAction.renamed =>
      '${me ? 'Cambiaste' : '$actor cambió'} el nombre a «$title»',
    SystemAction.photoChanged =>
      '${me ? 'Cambiaste' : '$actor cambió'} la foto',
    SystemAction.descriptionChanged =>
      '${me ? 'Cambiaste' : '$actor cambió'} la descripción',
    SystemAction.promoted => () {
      final plural = e.targets.length > 1 ? 'es' : '';
      if (me) return 'Nombraste administrador$plural $objects';
      if (onlyMe) return '$actor te nombró administrador';
      return '$actor nombró administrador$plural $objects';
    }(),
    SystemAction.demoted =>
      me
          ? 'Quitaste como administrador $objects'
          : (onlyMe
                ? '$actor te quitó como administrador'
                : '$actor quitó como administrador $objects'),
  };
}

String _joinNames(List<String> names) => switch (names.length) {
  0 => '',
  1 => names.first,
  _ => '${names.sublist(0, names.length - 1).join(', ')} y ${names.last}',
};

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
    this.system,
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

  /// Solo en mensajes de tipo [MessageType.system].
  final SystemEvent? system;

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
