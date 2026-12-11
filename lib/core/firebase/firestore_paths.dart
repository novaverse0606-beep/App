/// Rutas de Firestore / Storage / RTDB centralizadas.
/// Deben coincidir con `docs/DATA_MODEL.md` y las reglas de seguridad.
abstract final class FirestorePaths {
  static const users = 'users';
  static const usernames = 'usernames';
  static const presence = 'presence';
  static const chats = 'chats';
  static const stories = 'stories';
  static const notifications = 'notifications';
  static const aiMemory = 'aiMemory';

  static String user(String uid) => '$users/$uid';
  static String username(String name) => '$usernames/$name';
  static String userPresence(String uid) => '$presence/$uid';
  static String privateSettings(String uid) => '$users/$uid/private/settings';
  static String aiSettings(String uid) => '$users/$uid/private/ai';
  static String contacts(String uid) => '$users/$uid/contacts';
  static String chatSettings(String uid) => '$users/$uid/chatSettings';
  static String starred(String uid) => '$users/$uid/starred';
  static String devices(String uid) => '$users/$uid/devices';
  static String chat(String chatId) => '$chats/$chatId';
  static String messages(String chatId) => '$chats/$chatId/messages';
  static String storyViewers(String storyId) => '$stories/$storyId/viewers';
  static String activity(String uid) => '$notifications/$uid/items';
  static String memoryEntries(String uid) => '$aiMemory/$uid/entries';
}

abstract final class StoragePaths {
  static String avatar(String uid, String fileName) =>
      'users/$uid/avatar/$fileName';
  static String chatImage(String chatId, String fileName) =>
      'chats/$chatId/images/$fileName';
  static String chatFile(String chatId, String fileName) =>
      'chats/$chatId/files/$fileName';
  static String chatVoice(String chatId, String fileName) =>
      'chats/$chatId/voice/$fileName';
  static String groupPhoto(String chatId, String fileName) =>
      'groups/$chatId/photo/$fileName';
  static String story(String uid, String fileName) => 'stories/$uid/$fileName';
}

abstract final class RealtimePaths {
  static String status(String uid) => 'status/$uid';
  static String typingChat(String chatId) => 'typing/$chatId';
  static String typing(String chatId, String uid) => 'typing/$chatId/$uid';
}
