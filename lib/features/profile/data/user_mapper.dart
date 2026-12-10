import '../../../core/firebase/firestore_converters.dart';
import '../../../core/utils/search_keys.dart';
import '../domain/app_user.dart';

abstract final class UserMapper {
  static AppUser fromFirestore(String uid, Map<String, Object?> data) => AppUser(
        uid: uid,
        username: FirestoreRead.string(data['username']),
        displayName: FirestoreRead.string(data['displayName']),
        bio: FirestoreRead.string(data['bio']),
        photoUrl: FirestoreRead.stringOrNull(data['photoUrl']),
        createdAt: FirestoreRead.date(data['createdAt']),
      );

  /// Documento completo (creación). `createdAt` pasa a `serverTimestamp`.
  static Map<String, Object?> toFirestore(AppUser user) => {
        'username': user.username,
        'displayName': user.displayName,
        'bio': user.bio,
        'photoUrl': user.photoUrl,
        'createdAt': writeDate(user.createdAt),
        'searchKeys': searchKeysFor(user.username, user.displayName),
      };

  static List<String> searchKeysFor(String username, String displayName) =>
      SearchKeys.prefixes([username, displayName]);
}
