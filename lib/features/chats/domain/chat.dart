import 'message.dart';

enum ChatType { direct, group, channel }

/// Marcas de entrega/lectura de un miembro.
class MemberState {
  const MemberState({this.deliveredAt, this.readAt});

  final DateTime? deliveredAt;
  final DateTime? readAt;
}

/// Resumen del último mensaje, desnormalizado en el chat para la lista.
class LastMessage {
  const LastMessage({
    required this.id,
    required this.senderId,
    required this.type,
    required this.preview,
    this.createdAt,
    this.system,
  });

  final String id;
  final String senderId;
  final MessageType type;
  final String preview;
  final DateTime? createdAt;

  /// En avisos de sistema, para mostrarlos con los nombres actuales.
  final SystemEvent? system;
}

/// Conversación (`chats/{chatId}`): directa, grupo o canal de difusión.
class Chat {
  const Chat({
    required this.id,
    required this.type,
    required this.members,
    this.admins = const [],
    this.title,
    this.photoUrl,
    this.description,
    this.createdBy,
    this.createdAt,
    this.lastMessage,
    this.lastMessageAt,
    this.memberState = const {},
    this.typing = const {},
    this.unreadCounts = const {},
    this.pinnedMessageIds = const [],
    this.isPublic = false,
  });

  /// Máximo de miembros de un grupo y de suscriptores de un canal.
  static const maxGroupMembers = 256;
  static const maxChannelMembers = 5000;

  final String id;
  final ChatType type;
  final List<String> members;
  final List<String> admins;
  final String? title;
  final String? photoUrl;
  final String? description;
  final String? createdBy;
  final DateTime? createdAt;
  final LastMessage? lastMessage;
  final DateTime? lastMessageAt;
  final Map<String, MemberState> memberState;

  /// uid → última vez que escribió algo.
  final Map<String, DateTime> typing;

  /// uid → mensajes sin leer (mantenido por Cloud Functions).
  final Map<String, int> unreadCounts;
  final List<String> pinnedMessageIds;

  /// Canales públicos: cualquiera puede encontrarlos, leerlos y unirse.
  final bool isPublic;

  bool get isDirect => type == ChatType.direct;

  /// En chats directos, el otro participante.
  String? otherMemberId(String myUid) => isDirect
      ? members.firstWhere((m) => m != myUid, orElse: () => myUid)
      : null;

  bool isAdmin(String uid) => admins.contains(uid);

  /// En canales solo publican administradores.
  bool canPost(String uid) =>
      members.contains(uid) && (type != ChatType.channel || isAdmin(uid));

  /// Se pueden editar nombre/foto/miembros.
  bool canManage(String uid) => !isDirect && isAdmin(uid);

  bool isMember(String uid) => members.contains(uid);

  /// Canal público al que [uid] todavía no se unió (vista previa).
  bool canJoin(String uid) =>
      type == ChatType.channel && isPublic && !members.contains(uid);

  int get maxMembers =>
      type == ChatType.channel ? maxChannelMembers : maxGroupMembers;

  int unreadFor(String uid) => unreadCounts[uid] ?? 0;

  /// Usuarios (excepto [myUid]) que escribieron hace menos de [timeout].
  List<String> typingUsers(
    String myUid, {
    required DateTime now,
    required Duration timeout,
  }) => [
    for (final e in typing.entries)
      if (e.key != myUid && now.difference(e.value) < timeout) e.key,
  ];
}

/// Ajustes privados de un usuario sobre un chat
/// (`users/{uid}/chatSettings/{chatId}`).
class ChatSettings {
  const ChatSettings({
    this.muted = false,
    this.mutedUntil,
    this.archived = false,
    this.pinned = false,
    this.pinnedAt,
  });

  static const defaults = ChatSettings();

  final bool muted;

  /// `null` + [muted] = silenciado indefinidamente.
  final DateTime? mutedUntil;
  final bool archived;
  final bool pinned;
  final DateTime? pinnedAt;

  bool isMutedAt(DateTime now) =>
      muted && (mutedUntil == null || mutedUntil!.isAfter(now));

  ChatSettings copyWith({
    bool? muted,
    DateTime? mutedUntil,
    bool clearMutedUntil = false,
    bool? archived,
    bool? pinned,
    DateTime? pinnedAt,
  }) => ChatSettings(
    muted: muted ?? this.muted,
    mutedUntil: clearMutedUntil ? null : (mutedUntil ?? this.mutedUntil),
    archived: archived ?? this.archived,
    pinned: pinned ?? this.pinned,
    pinnedAt: pinnedAt ?? this.pinnedAt,
  );
}
