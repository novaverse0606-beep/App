import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/errors/result.dart';
import '../../core/firebase/firebase_error_mapper.dart';
import '../../core/firebase/firestore_converters.dart';
import '../../core/firebase/firestore_paths.dart';
import '../domain/ai_repositories.dart';
import '../domain/memory_entry.dart';

class FirestoreMemoryRepository implements MemoryRepository {
  FirestoreMemoryRepository(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, Object?>> _entries(String uid) =>
      _db.collection(FirestorePaths.memoryEntries(uid));

  static MemoryEntry fromFirestore(
    String uid,
    String id,
    Map<String, Object?> d,
  ) {
    final source = FirestoreRead.map(d['source']);
    final chatId = FirestoreRead.stringOrNull(source['chatId']);
    return MemoryEntry(
      id: id,
      ownerUid: uid,
      text: FirestoreRead.string(d['text']),
      kind: FirestoreRead.enumByName(
        MemoryKind.values,
        d['kind'],
        MemoryKind.fact,
      ),
      source: chatId == null
          ? null
          : MemorySource(
              chatId: chatId,
              messageIds: FirestoreRead.stringList(source['messageIds']),
            ),
      createdAt: FirestoreRead.date(d['createdAt']),
      lastUsedAt: FirestoreRead.date(d['lastUsedAt']),
    );
  }

  @override
  Stream<List<MemoryEntry>> watchAll(String uid) => _entries(uid)
      .orderBy('createdAt', descending: true)
      .limit(MemoryRepository.maxEntries)
      .snapshots()
      .map((s) => [for (final d in s.docs) fromFirestore(uid, d.id, d.data())]);

  @override
  Future<Result<void>> delete(String uid, String entryId) => guard(
    () => _entries(uid).doc(entryId).delete(),
    mapError: mapFirebaseError,
  );

  Future<void> _deleteAll(Query<Map<String, Object?>> query) async {
    for (;;) {
      final page = await query.limit(400).get();
      if (page.docs.isEmpty) return;
      final batch = _db.batch();
      for (final d in page.docs) {
        batch.delete(d.reference);
      }
      await batch.commit();
    }
  }

  @override
  Future<Result<void>> deleteAll(String uid) =>
      guard(() => _deleteAll(_entries(uid)), mapError: mapFirebaseError);

  @override
  Future<Result<void>> deleteFromChat(String uid, String chatId) => guard(
    () => _deleteAll(_entries(uid).where('source.chatId', isEqualTo: chatId)),
    mapError: mapFirebaseError,
  );
}
