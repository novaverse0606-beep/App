import '../../../core/firebase/firestore_converters.dart';
import '../domain/chat.dart';
import '../domain/message.dart';
import 'message_mapper.dart';

abstract final class ChatMapper {
  static Chat fromFirestore(String id, Map<String, Object?> data) => Chat(
    id: id,
    type: FirestoreRead.enumByName(
      ChatType.values,
      data['type'],
      ChatType.direct,
    ),
    members: FirestoreRead.stringList(data['members']),
    admins: FirestoreRead.stringList(data['admins']),
    title: FirestoreRead.stringOrNull(data['title']),
    photoUrl: FirestoreRead.stringOrNull(data['photoUrl']),
    description: FirestoreRead.stringOrNull(data['description']),
    createdBy: FirestoreRead.stringOrNull(data['createdBy']),
    createdAt: FirestoreRead.date(data['createdAt']),
    lastMessage: _lastMessage(data['lastMessage']),
    lastMessageAt: FirestoreRead.date(data['lastMessageAt']),
    memberState: {
      for (final e in FirestoreRead.map(data['memberState']).entries)
        e.key: MemberState(
          deliveredAt: FirestoreRead.date(
            FirestoreRead.map(e.value)['deliveredAt'],
          ),
          readAt: FirestoreRead.date(FirestoreRead.map(e.value)['readAt']),
        ),
    },
    typing: FirestoreRead.dateMap(data['typing']),
    unreadCounts: {
      for (final e in FirestoreRead.map(data['unread']).entries)
        e.key: ?FirestoreRead.integer(e.value),
    },
    pinnedMessageIds: FirestoreRead.stringList(data['pinnedMessageIds']),
    isPublic: FirestoreRead.boolean(data['isPublic']),
  );

  static LastMessage? _lastMessage(Object? raw) {
    if (raw is! Map) return null;
    final m = FirestoreRead.map(raw);
    return LastMessage(
      id: FirestoreRead.string(m['id']),
      senderId: FirestoreRead.string(m['senderId']),
      type: FirestoreRead.enumByName(
        MessageType.values,
        m['type'],
        MessageType.text,
      ),
      preview: FirestoreRead.string(m['preview']),
      createdAt: FirestoreRead.date(m['createdAt']),
      system: MessageMapper.systemFrom(m['system']),
    );
  }

  static ChatSettings settingsFromFirestore(Map<String, Object?> data) =>
      ChatSettings(
        muted: FirestoreRead.boolean(data['muted']),
        mutedUntil: FirestoreRead.date(data['mutedUntil']),
        archived: FirestoreRead.boolean(data['archived']),
        pinned: FirestoreRead.boolean(data['pinned']),
        pinnedAt: FirestoreRead.date(data['pinnedAt']),
      );

  static Map<String, Object?> settingsToFirestore(ChatSettings s) => {
    'muted': s.muted,
    'mutedUntil': s.mutedUntil == null ? null : writeDate(s.mutedUntil),
    'archived': s.archived,
    'pinned': s.pinned,
    'pinnedAt': s.pinned ? writeDate(s.pinnedAt) : null,
  };
}
