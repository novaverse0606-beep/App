import '../../../core/errors/result.dart';
import 'message.dart';

abstract interface class MessageRepository {
  /// Últimos [limit] mensajes en tiempo real (más reciente primero).
  Stream<List<Message>> watchMessages(String chatId, {int limit = 50});

  /// Paginación hacia atrás.
  Future<Result<List<Message>>> loadOlder(
    String chatId, {
    required DateTime before,
    int limit = 50,
  });

  /// Envía y actualiza `lastMessage` del chat en un mismo batch.
  Future<Result<String>> send(String senderUid, OutgoingMessage message);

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

  Future<Result<List<Message>>> starredMessages(String uid);

  /// Busca mensajes que contengan todas las palabras de [query].
  Future<Result<List<Message>>> search(String chatId, String query);
}
