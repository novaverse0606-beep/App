import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/firebase/firebase_error_mapper.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../../../core/utils/search_keys.dart';
import '../../media/domain/media_repository.dart';
import '../domain/app_user.dart';
import '../domain/profile_repository.dart';
import 'user_mapper.dart';

class FirestoreProfileRepository implements ProfileRepository {
  FirestoreProfileRepository(this._db, this._media);

  final FirebaseFirestore _db;
  final MediaRepository _media;

  DocumentReference<Map<String, Object?>> _user(String uid) =>
      _db.doc(FirestorePaths.user(uid));
  DocumentReference<Map<String, Object?>> _username(String name) =>
      _db.doc(FirestorePaths.username(name));

  @override
  Stream<AppUser?> watchUser(String uid) => _user(uid)
      .snapshots()
      .map((s) => s.exists ? UserMapper.fromFirestore(uid, s.data()!) : null);

  @override
  Future<Result<AppUser?>> getUser(String uid) => guard(() async {
    final s = await _user(uid).get();
    return s.exists ? UserMapper.fromFirestore(uid, s.data()!) : null;
  }, mapError: mapFirebaseError);

  @override
  Future<Result<bool>> isUsernameAvailable(String username) => guard(() async {
    final name = ProfileValidator.normalizeUsername(username);
    if (ProfileValidator.username(name) != null) return false;
    return !(await _username(name).get()).exists;
  }, mapError: mapFirebaseError);

  @override
  Future<Result<AppUser>> createProfile({
    required String uid,
    required String username,
    required String displayName,
  }) => guard(() async {
    final name = ProfileValidator.normalizeUsername(username);
    _validate(ProfileValidator.username(name));
    _validate(ProfileValidator.displayName(displayName));
    final user = AppUser(
      uid: uid,
      username: name,
      displayName: displayName.trim(),
    );
    await _db.runTransaction((tx) async {
      final reserved = await tx.get(_username(name));
      if (reserved.exists && reserved.data()?['uid'] != uid) {
        throw const ConflictFailure('Ese nombre de usuario ya está en uso.');
      }
      tx.set(_username(name), {'uid': uid});
      tx.set(_user(uid), UserMapper.toFirestore(user));
    });
    return user;
  }, mapError: mapFirebaseError);

  @override
  Future<Result<void>> updateProfile(
    String uid, {
    String? displayName,
    String? bio,
    File? photo,
    bool removePhoto = false,
  }) => guard(() async {
    if (displayName != null) {
      _validate(ProfileValidator.displayName(displayName));
    }
    if (bio != null) _validate(ProfileValidator.bio(bio));

    final current = await getUser(uid);
    final user =
        current.valueOrNull ??
        (throw const NotFoundFailure('No se encontró tu perfil.'));

    final update = <String, Object?>{};
    String? oldPhotoPath;
    if (photo != null) {
      final path = StoragePaths.avatar(
        uid,
        'avatar_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      final uploaded = await _media.upload(
        file: photo,
        storagePath: path,
        mimeType: 'image/jpeg',
      );
      update['photoUrl'] = uploaded.fold((f) => f.url, (f) => throw f);
      oldPhotoPath = _avatarPath(user.photoUrl);
    } else if (removePhoto) {
      update['photoUrl'] = null;
      oldPhotoPath = _avatarPath(user.photoUrl);
    }
    if (bio != null) update['bio'] = bio.trim();
    if (displayName != null) {
      update['displayName'] = displayName.trim();
      update['searchKeys'] = UserMapper.searchKeysFor(
        user.username,
        displayName.trim(),
      );
    }
    if (update.isEmpty) return;
    await _user(uid).update(update);
    // La foto anterior se borra después: si falla, solo queda huérfana.
    if (oldPhotoPath != null) await _media.delete(oldPhotoPath);
  }, mapError: mapFirebaseError);

  @override
  Future<Result<void>> changeUsername(String uid, String newUsername) => guard(
    () async {
      final name = ProfileValidator.normalizeUsername(newUsername);
      _validate(ProfileValidator.username(name));
      await _db.runTransaction((tx) async {
        final userSnap = await tx.get(_user(uid));
        if (!userSnap.exists) throw const NotFoundFailure();
        final user = UserMapper.fromFirestore(uid, userSnap.data()!);
        if (user.username == name) return;
        final reserved = await tx.get(_username(name));
        if (reserved.exists) {
          throw const ConflictFailure('Ese nombre de usuario ya está en uso.');
        }
        tx.set(_username(name), {'uid': uid});
        tx.delete(_username(user.username));
        tx.update(_user(uid), {
          'username': name,
          'searchKeys': UserMapper.searchKeysFor(name, user.displayName),
        });
      });
    },
    mapError: mapFirebaseError,
  );

  @override
  Future<Result<List<AppUser>>> searchUsers(String query, {int limit = 20}) =>
      guard(() async {
        final words = SearchKeys.normalize(query)
            .replaceAll('@', '')
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .toList();
        if (words.isEmpty) return const <AppUser>[];
        // Firestore admite un solo array-contains: se consulta por la palabra
        // más larga y se filtran las demás en el cliente.
        words.sort((a, b) => b.length.compareTo(a.length));
        final key = words.first.length > 15
            ? words.first.substring(0, 15)
            : words.first;
        final snap = await _db
            .collection(FirestorePaths.users)
            .where('searchKeys', arrayContains: key)
            .limit(limit)
            .get();
        return snap.docs
            .where((d) {
              final keys =
                  (d.data()['searchKeys'] as List?)?.cast<String>() ?? const [];
              return words.every(
                (w) => keys.contains(w.length > 15 ? w.substring(0, 15) : w),
              );
            })
            .map((d) => UserMapper.fromFirestore(d.id, d.data()))
            .toList();
      }, mapError: mapFirebaseError);

  /// Extrae la ruta de Storage de una URL de descarga propia.
  static String? _avatarPath(String? url) {
    if (url == null) return null;
    final match = RegExp(r'/o/([^?]+)').firstMatch(url);
    if (match == null) return null;
    final path = Uri.decodeComponent(match.group(1)!);
    return path.startsWith('users/') && path.contains('/avatar/') ? path : null;
  }

  static void _validate(String? error) {
    if (error != null) throw ValidationFailure(error);
  }
}
