import '../../../core/errors/result.dart';
import 'message.dart';

/// Mensaje destacado junto con el chat al que pertenece.
class StarredMessage {
  const StarredMessage({required this.message, this.starredAt});

  final Message message;
  final DateTime? starredAt;
}

abstract interface class MessageRepository {
  /// Últimos [limit] mensajes en tiempo real (más reciente primero).
  /// Para paginar hacia atrás se vuelve a escuchar con un [limit] mayor:
  /// los documentos ya descargados salen de la caché local y los antiguos
  /// también reciben ediciones y reacciones en vivo.
  Stream<List<Message>> watchMessages(String chatId, {int limit = 50});

  /// Un mensaje concreto en tiempo real (p. ej. el fijado).
  Stream<Message?> watchMessage(String chatId, String messageId);

  /// Envía y actualiza `lastMessage` del chat en un mismo batch.
  /// Sin conexión, el mensaje se guarda en la caché local y aparece como
  /// pendiente; el `Future` termina cuando el servidor lo confirma.
  Future<Result<String>> send(String senderUid, OutgoingMessage message);

  /// La vista previa del chat la actualiza la Function `onMessageUpdated`
  /// (sin reordenar la lista de chats).
  Future<Result<void>> edit(String chatId, String messageId, String newText);

  Future<Result<void>> deleteForEveryone(String chatId, String messageId);

  Future<Result<void>> deleteForMe(String chatId, String messageId, String uid);

  /// [emoji] `null` quita la reacción.
  Future<Result<void>> react(
    String chatId,
    String messageId,
    String uid,
    String? emoji,
  );

  Future<Result<void>> forward(
    String senderUid,
    Message original,
    List<String> targetChatIds,
  );

  Future<Result<void>> setStarred(
    String uid,
    Message message, {
    required bool starred,
  });

  Stream<Set<String>> watchStarredIds(String uid);

  Future<Result<List<StarredMessage>>> starredMessages(String uid);

  /// Busca mensajes que contengan todas las palabras de [query].
  Future<Result<List<Message>>> search(String chatId, String query);
}
