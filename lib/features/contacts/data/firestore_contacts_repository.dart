import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/firebase/firebase_error_mapper.dart';
import '../../../core/firebase/firestore_converters.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../domain/contact.dart';
import '../domain/contacts_repository.dart';

class FirestoreContactsRepository implements ContactsRepository {
  FirestoreContactsRepository(this._db);

  final FirebaseFirestore _db;

  /// Límite práctico: las historias guardan los contactos en `viewerIds`
  /// (≤ 2000 según las reglas).
  static const maxContacts = 2000;

  CollectionReference<Map<String, Object?>> _col(String uid) =>
      _db.collection(FirestorePaths.contacts(uid));

  @override
  Stream<List<Contact>> watchContacts(String uid) =>
      _col(uid)
          .limit(maxContacts)
          .snapshots()
          .map(
            (snap) => [
              for (final d in snap.docs)
                Contact(
                  uid: d.id,
                  addedAt: FirestoreRead.date(d.data()['addedAt']),
                  alias: FirestoreRead.stringOrNull(d.data()['alias']),
                ),
            ],
          );

  @override
  Future<Result<List<String>>> contactIds(String uid) => guard(() async {
    final snap = await _col(uid).limit(maxContacts).get();
    return [for (final d in snap.docs) d.id];
  }, mapError: mapFirebaseError);

  @override
  Future<Result<void>> addContact(String uid, String contactUid) =>
      guard(() async {
        if (uid == contactUid) {
          throw const ValidationFailure('No puedes agregarte a ti.');
        }
        await _col(uid).doc(contactUid).set({'addedAt': writeDate(null)});
      }, mapError: mapFirebaseError);

  @override
  Future<Result<void>> removeContact(String uid, String contactUid) => guard(
    () => _col(uid).doc(contactUid).delete(),
    mapError: mapFirebaseError,
  );
}
