import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/firebase/firebase_error_mapper.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../../../core/utils/chat_ids.dart';
import '../domain/chat.dart';
import '../domain/chat_repository.dart';
import 'chat_mapper.dart';

class FirestoreChatRepository implements ChatRepository {
  FirestoreChatRepository(this._db);

  final FirebaseFirestore _db;

  DocumentReference<Map<String, Object?>> _chat(String chatId) =>
      _db.doc(FirestorePaths.chat(chatId));

  @override
  Stream<List<Chat>> watchChats(String uid) => _db
      .collection(FirestorePaths.chats)
      .where('members', arrayContains: uid)
      .orderBy('lastMessageAt', descending: true)
      .limit(300)
      .snapshots()
      .map(
        (snap) => [
          for (final d in snap.docs) ChatMapper.fromFirestore(d.id, d.data()),
        ],
      );

  @override
  Stream<Chat?> watchChat(String chatId) => _chat(chatId)
      .snapshots()
      .map((d) => d.exists ? ChatMapper.fromFirestore(d.id, d.data()!) : null);

  @override
  Future<Result<String>> openDirectChat(String myUid, String otherUid) =>
      guard(() async {
        if (myUid == otherUid) {
          throw const ValidationFailure('No puedes abrir un chat contigo.');
        }
        final id = directChatId(myUid, otherUid);
        final ref = _chat(id);
        // La regla `get` permite leer un chat inexistente para comprobarlo.
        final existing = await ref.get();
        if (existing.exists) return id;
        final members = [myUid, otherUid]..sort();
        await ref.set({
          'type': ChatType.direct.name,
          'members': members,
          'admins': <String>[],
          'title': null,
          'photoUrl': null,
          'description': null,
          'createdBy': myUid,
          'createdAt': FieldValue.serverTimestamp(),
          'lastMessage': null,
          'lastMessageAt': FieldValue.serverTimestamp(),
          'memberState': <String, Object?>{},
          'typing': <String, Object?>{},
          'unread': <String, Object?>{},
          'pinnedMessageIds': <String>[],
        });
        return id;
      }, mapError: mapFirebaseError);

  @override
  Future<Result<void>> setTyping(
    String chatId,
    String uid, {
    required bool typing,
  }) => guard(
    () => _chat(chatId).update({
      'typing.$uid': typing
          ? FieldValue.serverTimestamp()
          : FieldValue.delete(),
    }),
    mapError: mapFirebaseError,
  );

  @override
  Future<Result<void>> markDelivered(String chatId, String uid) => guard(
    () => _chat(chatId)
        .update({'memberState.$uid.deliveredAt': FieldValue.serverTimestamp()}),
    mapError: mapFirebaseError,
  );

  @override
  Future<Result<void>> markRead(String chatId, String uid) => guard(
    () => _chat(chatId).update({
      'memberState.$uid.deliveredAt': FieldValue.serverTimestamp(),
      'memberState.$uid.readAt': FieldValue.serverTimestamp(),
      'unread.$uid': 0,
    }),
    mapError: mapFirebaseError,
  );

  @override
  Future<Result<void>> setPinnedMessage(
    String chatId,
    String messageId, {
    required bool pinned,
  }) => guard(
    () => _chat(chatId).update({
      'pinnedMessageIds': pinned
          ? FieldValue.arrayUnion([messageId])
          : FieldValue.arrayRemove([messageId]),
    }),
    mapError: mapFirebaseError,
  );

  @override
  Stream<Map<String, ChatSettings>> watchChatSettings(String uid) => _db
      .collection(FirestorePaths.chatSettings(uid))
      .snapshots()
      .map(
        (snap) => {
          for (final d in snap.docs)
            d.id: ChatMapper.settingsFromFirestore(d.data()),
        },
      );

  @override
  Future<Result<void>> updateChatSettings(
    String uid,
    String chatId,
    ChatSettings settings,
  ) => guard(
    () => _db
        .doc('${FirestorePaths.chatSettings(uid)}/$chatId')
        .set(ChatMapper.settingsToFirestore(settings)),
    mapError: mapFirebaseError,
  );
}
