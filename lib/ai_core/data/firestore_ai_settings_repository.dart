import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../../core/firebase/firebase_error_mapper.dart';
import '../../core/firebase/firestore_converters.dart';
import '../../core/firebase/firestore_paths.dart';
import '../domain/ai_repositories.dart';
import '../domain/ai_settings.dart';

class FirestoreAiSettingsRepository implements AiSettingsRepository {
  FirestoreAiSettingsRepository(this._db);

  final FirebaseFirestore _db;

  static const maxAuthorizedChats = 500;

  DocumentReference<Map<String, Object?>> _doc(String uid) =>
      _db.doc(FirestorePaths.aiSettings(uid));

  static AiSettings fromFirestore(Map<String, Object?>? d) => d == null
      ? AiSettings.disabled
      : AiSettings(
          enabled: FirestoreRead.boolean(d['enabled']),
          learningEnabled: FirestoreRead.boolean(d['learningEnabled']),
          transcriptionEnabled: FirestoreRead.boolean(
            d['transcriptionEnabled'],
          ),
          authorizedChatIds: FirestoreRead.stringList(d['authorizedChatIds'])
              .toSet(),
          includeOthersMessages: FirestoreRead.boolean(
            d['includeOthersMessages'],
          ),
        );

  @override
  Stream<AiSettings> watch(String uid) =>
      _doc(uid).snapshots().map((s) => fromFirestore(s.data()));

  @override
  Future<Result<void>> save(String uid, AiSettings s) => guard(() {
    if (s.authorizedChatIds.length > maxAuthorizedChats) {
      throw const ValidationFailure(
        'Puedes autorizar como máximo $maxAuthorizedChats chats.',
      );
    }
    return _doc(uid).set({
      'enabled': s.enabled,
      'learningEnabled': s.learningEnabled,
      'transcriptionEnabled': s.transcriptionEnabled,
      'authorizedChatIds': s.authorizedChatIds.toList()..sort(),
      'includeOthersMessages': s.includeOthersMessages,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }, mapError: mapFirebaseError);
}
