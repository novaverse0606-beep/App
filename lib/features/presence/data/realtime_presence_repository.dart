import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_database/firebase_database.dart';

import '../../../core/firebase/firestore_converters.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../domain/presence_repository.dart';
import '../domain/user_presence.dart';

/// Escribe el estado en Realtime Database (que detecta desconexiones con
/// `onDisconnect`) y lee el reflejo en Firestore (`presence/{uid}`) que
/// mantiene la Cloud Function `mirrorPresence` aplicando la privacidad.
class RealtimePresenceRepository implements PresenceRepository {
  RealtimePresenceRepository(this._rtdb, this._db);

  final FirebaseDatabase _rtdb;
  final FirebaseFirestore _db;

  static Map<String, Object> _status(String state) => {
    'state': state,
    'lastChanged': ServerValue.timestamp,
  };

  @override
  Future<void> goOnline(String uid) async {
    final ref = _rtdb.ref(RealtimePaths.status(uid));
    // Primero se registra la desconexión: si la red cae, el servidor la aplica.
    await ref.onDisconnect().set(_status('offline'));
    await ref.set(_status('online'));
  }

  @override
  Future<void> goOffline(String uid) async {
    final ref = _rtdb.ref(RealtimePaths.status(uid));
    await ref.set(_status('offline'));
    await ref.onDisconnect().cancel();
  }

  @override
  Stream<UserPresence> watchPresence(String uid) =>
      _db.doc(FirestorePaths.userPresence(uid)).snapshots().map((s) {
        final d = s.data();
        if (d == null) return UserPresence.unknown;
        return UserPresence(
          online: FirestoreRead.boolean(d['online']),
          lastSeen: FirestoreRead.date(d['lastSeen']),
        );
      });
}
