import '../../../core/errors/result.dart';
import 'chat.dart';

/// Operaciones comunes a todos los chats. La gestión de grupos y canales
/// (crear, miembros, administradores) vive en `GroupRepository` (Etapa 6).
abstract interface class ChatRepository {
  /// Chats del usuario ordenados por último mensaje.
  Stream<List<Chat>> watchChats(String uid);

  Stream<Chat?> watchChat(String chatId);

  /// Abre (o crea) el chat directo con [otherUid]. Devuelve el id.
  Future<Result<String>> openDirectChat(String myUid, String otherUid);

  Future<Result<void>> setTyping(
    String chatId,
    String uid, {
    required bool typing,
  });

  Future<Result<void>> markDelivered(String chatId, String uid);

  /// Marca leído y reinicia el contador de no leídos.
  Future<Result<void>> markRead(String chatId, String uid);

  Future<Result<void>> setPinnedMessage(
    String chatId,
    String messageId, {
    required bool pinned,
  });

  /// Ajustes privados (silenciar / archivar / fijar) de todos los chats.
  Stream<Map<String, ChatSettings>> watchChatSettings(String uid);

  Future<Result<void>> updateChatSettings(
    String uid,
    String chatId,
    ChatSettings settings,
  );
}
