import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/errors/result.dart';
import '../../../core/firebase/firebase_error_mapper.dart';
import '../../../core/firebase/firestore_converters.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../domain/activity_item.dart';

class FirestoreActivityRepository implements ActivityRepository {
  FirestoreActivityRepository(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, Object?>> _items(String uid) =>
      _db.collection(FirestorePaths.activity(uid));

  static const _types = {
    'reaction': ActivityType.reaction,
    'story_reply': ActivityType.storyReply,
    'group_added': ActivityType.groupAdded,
    'contact_added': ActivityType.contactAdded,
  };

  static ActivityItem fromFirestore(String id, Map<String, Object?> d) =>
      ActivityItem(
        id: id,
        type: _types[d['type']] ?? ActivityType.unknown,
        actorId: FirestoreRead.string(d['actorId']),
        chatId: FirestoreRead.stringOrNull(d['chatId']),
        messageId: FirestoreRead.stringOrNull(d['messageId']),
        storyId: FirestoreRead.stringOrNull(d['storyId']),
        emoji: FirestoreRead.stringOrNull(d['emoji']),
        preview: FirestoreRead.stringOrNull(d['preview']),
        title: FirestoreRead.stringOrNull(d['title']),
        read: FirestoreRead.boolean(d['read']),
        createdAt: FirestoreRead.date(d['createdAt']),
      );

  @override
  Stream<List<ActivityItem>> watch(String uid) => _items(uid)
      .orderBy('createdAt', descending: true)
      .limit(ActivityItem.pageSize)
      .snapshots()
      .map(
        (s) => [
          for (final d in s.docs)
            if (_types.containsKey(d.data()['type']))
              fromFirestore(d.id, d.data()),
        ],
      );

  @override
  Future<Result<void>> markRead(String uid, Iterable<String> ids) =>
      guard(() async {
        final list = ids.toList();
        // Un lote admite hasta 500 escrituras.
        for (var i = 0; i < list.length; i += 450) {
          final batch = _db.batch();
          for (final id in list.skip(i).take(450)) {
            batch.update(_items(uid).doc(id), {'read': true});
          }
          await batch.commit();
        }
      }, mapError: mapFirebaseError);

  @override
  Future<Result<void>> delete(String uid, String id) =>
      guard(() => _items(uid).doc(id).delete(), mapError: mapFirebaseError);
}
