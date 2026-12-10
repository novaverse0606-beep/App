import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/errors/result.dart';
import '../../../core/firebase/firebase_error_mapper.dart';
import '../../../core/firebase/firestore_converters.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../domain/privacy_settings.dart';

class FirestoreSettingsRepository implements SettingsRepository {
  FirestoreSettingsRepository(this._db);

  final FirebaseFirestore _db;

  DocumentReference<Map<String, Object?>> _doc(String uid) =>
      _db.doc(FirestorePaths.privateSettings(uid));

  @override
  Stream<PrivacySettings> watchPrivacy(String uid) =>
      _doc(uid).snapshots().map((s) {
        final privacy = FirestoreRead.map(s.data()?['privacy']);
        return PrivacySettings(
          lastSeen: FirestoreRead.enumByName(
            LastSeenVisibility.values,
            privacy['lastSeen'],
            LastSeenVisibility.everyone,
          ),
        );
      });

  @override
  Future<Result<void>> savePrivacy(String uid, PrivacySettings settings) =>
      guard(
        () => _doc(uid).set({
          'privacy': {'lastSeen': settings.lastSeen.name},
        }, SetOptions(merge: true)),
        mapError: mapFirebaseError,
      );
}
