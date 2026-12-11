import '../../../core/firebase/firestore_converters.dart';
import '../domain/message.dart';

abstract final class MessageMapper {
  static Message fromFirestore(
    String id,
    String chatId,
    Map<String, Object?> data, {
    bool isPending = false,
  }) {
    final type = FirestoreRead.enumByName(
      MessageType.values,
      data['type'],
      MessageType.text,
    );
    return Message(
      id: id,
      chatId: chatId,
      senderId: FirestoreRead.string(data['senderId']),
      type: type,
      text: FirestoreRead.stringOrNull(data['text']),
      attachment: _attachment(data['attachment']),
      replyTo: _reply(data['replyTo']),
      forwardedFrom: _forward(data['forwardedFrom']),
      reactions: FirestoreRead.stringMap(data['reactions']),
      createdAt: FirestoreRead.date(data['createdAt']),
      editedAt: FirestoreRead.date(data['editedAt']),
      deletedForAll: FirestoreRead.boolean(data['deletedForAll']),
      deletedFor: FirestoreRead.stringList(data['deletedFor']),
      transcript: _transcript(data['transcript']),
      system: systemFrom(data['system']),
      encryption: FirestoreRead.string(data['enc'], 'none'),
      isPending: isPending,
    );
  }

  /// Documento nuevo. [encryptedText] ya pasó por `MessageCipher`.
  static Map<String, Object?> toFirestore({
    required String senderId,
    required OutgoingMessage message,
    required String? encryptedText,
    required String encryption,
    required List<String> keywords,
  }) => {
    'senderId': senderId,
    'type': message.type.name,
    'text': encryptedText,
    'enc': encryption,
    'attachment': message.attachment == null
        ? null
        : attachmentToMap(message.attachment!),
    'replyTo': message.replyTo == null ? null : replyToMap(message.replyTo!),
    'forwardedFrom': message.forwardedFrom == null
        ? null
        : {
            'chatId': message.forwardedFrom!.chatId,
            'messageId': message.forwardedFrom!.messageId,
            'senderId': message.forwardedFrom!.senderId,
          },
    'reactions': <String, String>{},
    'keywords': keywords,
    'deletedForAll': false,
    'deletedFor': <String>[],
    'createdAt': writeDate(null),
  };

  static Map<String, Object?> attachmentToMap(MessageAttachment a) => {
    'url': a.url,
    'storagePath': a.storagePath,
    'mimeType': a.mimeType,
    'sizeBytes': a.sizeBytes,
    if (a.name != null) 'name': a.name,
    if (a.width != null) 'width': a.width,
    if (a.height != null) 'height': a.height,
    if (a.durationMs != null) 'durationMs': a.durationMs,
    if (a.waveform.isNotEmpty) 'waveform': a.waveform,
  };

  static Map<String, Object?> replyToMap(ReplyReference r) => {
    'messageId': r.messageId,
    'senderId': r.senderId,
    'preview': r.preview,
    'type': r.type.name,
    if (r.storyId != null) 'storyId': r.storyId,
  };

  static MessageAttachment? _attachment(Object? raw) {
    if (raw is! Map) return null;
    final m = FirestoreRead.map(raw);
    final url = FirestoreRead.stringOrNull(m['url']);
    if (url == null) return null;
    return MessageAttachment(
      url: url,
      storagePath: FirestoreRead.string(m['storagePath']),
      mimeType: FirestoreRead.string(m['mimeType'], 'application/octet-stream'),
      sizeBytes: FirestoreRead.integer(m['sizeBytes']) ?? 0,
      name: FirestoreRead.stringOrNull(m['name']),
      width: FirestoreRead.integer(m['width']),
      height: FirestoreRead.integer(m['height']),
      durationMs: FirestoreRead.integer(m['durationMs']),
      waveform: m['waveform'] is List
          ? (m['waveform']! as List)
                .whereType<num>()
                .map((v) => v.toDouble().clamp(0.0, 1.0))
                .toList(growable: false)
          : const [],
    );
  }

  static ReplyReference? _reply(Object? raw) {
    if (raw is! Map) return null;
    final m = FirestoreRead.map(raw);
    return ReplyReference(
      messageId: FirestoreRead.string(m['messageId']),
      senderId: FirestoreRead.string(m['senderId']),
      preview: FirestoreRead.string(m['preview']),
      type: FirestoreRead.enumByName(
        MessageType.values,
        m['type'],
        MessageType.text,
      ),
      storyId: FirestoreRead.stringOrNull(m['storyId']),
    );
  }

  static ForwardReference? _forward(Object? raw) {
    if (raw is! Map) return null;
    final m = FirestoreRead.map(raw);
    return ForwardReference(
      chatId: FirestoreRead.string(m['chatId']),
      messageId: FirestoreRead.string(m['messageId']),
      senderId: FirestoreRead.string(m['senderId']),
    );
  }

  static Transcript? _transcript(Object? raw) {
    if (raw is! Map) return null;
    final m = FirestoreRead.map(raw);
    return Transcript(
      status: FirestoreRead.enumByName(
        TranscriptStatus.values,
        m['status'],
        TranscriptStatus.pending,
      ),
      text: FirestoreRead.stringOrNull(m['text']),
      language: FirestoreRead.stringOrNull(m['lang']),
    );
  }

  static SystemEvent? systemFrom(Object? raw) {
    if (raw is! Map) return null;
    final m = FirestoreRead.map(raw);
    final action = SystemAction.values
        .where((a) => a.name == m['action'])
        .firstOrNull;
    if (action == null) return null;
    return SystemEvent(
      action: action,
      targets: FirestoreRead.stringList(m['targets']),
      title: FirestoreRead.stringOrNull(m['title']),
    );
  }
}
