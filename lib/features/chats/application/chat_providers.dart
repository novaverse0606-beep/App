import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../../auth/application/session.dart';
import '../../profile/application/profile_providers.dart';
import '../data/firestore_chat_repository.dart';
import '../data/firestore_group_repository.dart';
import '../data/firestore_message_repository.dart';
import '../data/realtime_typing_repository.dart';
import '../domain/chat.dart';
import '../domain/chat_repository.dart';
import '../domain/group_repository.dart';
import '../domain/message.dart';
import '../domain/message_repository.dart';
import '../domain/typing_repository.dart';

final chatRepositoryProvider = Provider<ChatRepository>(
  (ref) => FirestoreChatRepository(ref.watch(firestoreProvider)),
);

final messageRepositoryProvider = Provider<MessageRepository>(
  (ref) => FirestoreMessageRepository(
    ref.watch(firestoreProvider),
    ref.watch(mediaRepositoryProvider),
  ),
);

final typingRepositoryProvider = Provider<TypingRepository>(
  (ref) => RealtimeTypingRepository(ref.watch(realtimeDatabaseProvider)),
);

/// Quién está escribiendo en un chat (uid → hora de su última marca).
/// Se escucha solo mientras algo visible lo necesita.
final typingProvider = StreamProvider.autoDispose
    .family<Map<String, DateTime>, String>(
      (ref, chatId) => ref.watch(typingRepositoryProvider).watch(chatId),
    );

/// Todos los chats del usuario actual, en tiempo real.
final chatsProvider = StreamProvider<List<Chat>>((ref) {
  final uid = ref.watch(currentUidProvider);
  return ref.watch(chatRepositoryProvider).watchChats(uid);
});

/// Ajustes privados por chat (silenciado, archivado, fijado).
final chatSettingsProvider = StreamProvider<Map<String, ChatSettings>>((ref) {
  final uid = ref.watch(currentUidProvider);
  return ref.watch(chatRepositoryProvider).watchChatSettings(uid);
});

final chatProvider = StreamProvider.family<Chat?, String>(
  (ref, chatId) => ref.watch(chatRepositoryProvider).watchChat(chatId),
);

/// Un chat con los ajustes privados del usuario.
class ChatEntry {
  const ChatEntry(this.chat, this.settings);

  final Chat chat;
  final ChatSettings settings;
}

/// Lista de chats lista para mostrar: activos (fijados primero) y archivados.
class ChatListData {
  const ChatListData({required this.active, required this.archived});

  final List<ChatEntry> active;
  final List<ChatEntry> archived;

  /// Chats archivados con mensajes sin leer.
  int archivedUnread(String uid) =>
      archived.where((e) => e.chat.unreadFor(uid) > 0).length;
}

ChatListData buildChatList(
  List<Chat> chats,
  Map<String, ChatSettings> settings,
) {
  final active = <ChatEntry>[];
  final archived = <ChatEntry>[];
  for (final chat in chats) {
    // Un chat directo recién abierto sin mensajes no se muestra.
    if (chat.isDirect && chat.lastMessage == null) continue;
    final entry = ChatEntry(chat, settings[chat.id] ?? ChatSettings.defaults);
    (entry.settings.archived ? archived : active).add(entry);
  }
  DateTime at(ChatEntry e) =>
      e.chat.lastMessageAt ?? DateTime.fromMillisecondsSinceEpoch(0);
  int compare(ChatEntry a, ChatEntry b) {
    if (a.settings.pinned != b.settings.pinned) {
      return a.settings.pinned ? -1 : 1;
    }
    if (a.settings.pinned) {
      final pa = a.settings.pinnedAt ?? DateTime(0);
      final pb = b.settings.pinnedAt ?? DateTime(0);
      final byPin = pb.compareTo(pa);
      if (byPin != 0) return byPin;
    }
    return at(b).compareTo(at(a));
  }

  active.sort(compare);
  archived.sort((a, b) => at(b).compareTo(at(a)));
  return ChatListData(active: active, archived: archived);
}

final chatListProvider = Provider<AsyncValue<ChatListData>>((ref) {
  final chats = ref.watch(chatsProvider);
  final settings = ref.watch(chatSettingsProvider);
  return switch ((chats, settings)) {
    (AsyncData(value: final c), AsyncData(value: final s)) => AsyncData(
      buildChatList(c, s),
    ),
    (AsyncError(:final error, :final stackTrace), _) ||
    (
      _,
      AsyncError(:final error, :final stackTrace),
    ) => AsyncError(error, stackTrace),
    _ => const AsyncLoading(),
  };
});

/// Chats activos (no archivados ni silenciados) con mensajes sin leer:
/// el número que se muestra en la pestaña "Chats".
final unreadChatsCountProvider = Provider<int>((ref) {
  final data = ref.watch(chatListProvider).value;
  if (data == null) return 0;
  final uid = ref.watch(currentUidProvider);
  final now = DateTime.now();
  return data.active
      .where((e) => e.chat.unreadFor(uid) > 0 && !e.settings.isMutedAt(now))
      .length;
});

/// Cuántos mensajes recientes se escuchan en un chat; crece al paginar.
class MessageWindow extends Notifier<int> {
  MessageWindow(this.chatId);

  final String chatId;

  static const pageSize = 40;

  @override
  int build() => pageSize;

  void loadMore() => state += pageSize;
}

final messageWindowProvider = NotifierProvider.autoDispose
    .family<MessageWindow, int, String>(MessageWindow.new);

/// Ventana de mensajes recientes tal como llega de Firestore.
final _rawMessagesProvider = StreamProvider.autoDispose
    .family<List<Message>, String>((ref, chatId) {
      final limit = ref.watch(messageWindowProvider(chatId));
      return ref
          .watch(messageRepositoryProvider)
          .watchMessages(chatId, limit: limit);
    });

/// Mensajes visibles para el usuario (sin los "eliminados para mí"),
/// del más reciente al más antiguo.
final messagesProvider = Provider.autoDispose
    .family<AsyncValue<List<Message>>, String>((ref, chatId) {
      final uid = ref.watch(currentUidProvider);
      return ref
          .watch(_rawMessagesProvider(chatId))
          .whenData(
            (list) => [
              for (final m in list)
                if (m.isVisibleTo(uid)) m,
            ],
          );
    });

/// `true` si el chat puede tener mensajes más antiguos que los cargados.
final hasMoreMessagesProvider = Provider.autoDispose.family<bool, String>((
  ref,
  chatId,
) {
  final limit = ref.watch(messageWindowProvider(chatId));
  final raw = ref.watch(_rawMessagesProvider(chatId)).value;
  return raw != null && raw.length >= limit;
});

final pinnedMessageProvider = StreamProvider.autoDispose
    .family<Message?, ({String chatId, String messageId})>(
      (ref, key) => ref
          .watch(messageRepositoryProvider)
          .watchMessage(key.chatId, key.messageId),
    );

final starredIdsProvider = StreamProvider<Set<String>>((ref) {
  final uid = ref.watch(currentUidProvider);
  return ref.watch(messageRepositoryProvider).watchStarredIds(uid);
});

final groupRepositoryProvider = Provider<GroupRepository>(
  (ref) => FirestoreGroupRepository(
    ref.watch(firestoreProvider),
    ref.watch(mediaRepositoryProvider),
  ),
);
