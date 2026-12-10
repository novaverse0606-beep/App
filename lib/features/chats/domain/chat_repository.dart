import 'dart:io';

import '../../../core/errors/result.dart';
import 'chat.dart';

abstract interface class ChatRepository {
  /// Chats del usuario ordenados por último mensaje.
  Stream<List<Chat>> watchChats(String uid);

  Stream<Chat?> watchChat(String chatId);

  /// Abre (o crea) el chat directo con [otherUid]. Devuelve el id.
  Future<Result<String>> openDirectChat(String myUid, String otherUid);

  /// Crea un grupo o canal. Devuelve el id.
  Future<Result<String>> createGroup({
    required String creatorUid,
    required ChatType type,
    required String title,
    required List<String> memberIds,
    String? description,
    File? photo,
  });

  Future<Result<void>> updateGroupInfo(
    String chatId, {
    String? title,
    String? description,
    File? photo,
  });

  Future<Result<void>> addMembers(String chatId, List<String> uids);

  Future<Result<void>> removeMember(String chatId, String uid);

  Future<Result<void>> setAdmin(
    String chatId,
    String uid, {
    required bool admin,
  });

  Future<Result<void>> leave(String chatId, String uid);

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
