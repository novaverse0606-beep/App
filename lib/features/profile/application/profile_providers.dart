import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/result.dart';
import '../../../core/firebase/firebase_providers.dart';
import '../../auth/application/session.dart';
import '../../media/data/firebase_media_repository.dart';
import '../../media/domain/media_repository.dart';
import '../data/firestore_profile_repository.dart';
import '../domain/app_user.dart';
import '../domain/profile_repository.dart';

final mediaRepositoryProvider = Provider<MediaRepository>((ref) {
  final auth = ref.watch(firebaseAuthProvider);
  return FirebaseMediaRepository(
    ref.watch(firebaseStorageProvider),
    () => auth.currentUser?.uid,
  );
});

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => FirestoreProfileRepository(
    ref.watch(firestoreProvider),
    ref.watch(mediaRepositoryProvider),
  ),
);

/// Perfil público de cualquier usuario, en tiempo real.
final userProvider = StreamProvider.family<AppUser?, String>(
  (ref, uid) => ref.watch(profileRepositoryProvider).watchUser(uid),
);

/// Acciones sobre el perfil propio. El estado indica si hay una en curso.
class ProfileController extends Notifier<bool> {
  @override
  bool build() => false;

  Future<Result<T>> _run<T>(Future<Result<T>> Function() action) async {
    state = true;
    try {
      return await action();
    } finally {
      if (ref.mounted) state = false;
    }
  }

  Future<Result<void>> completeProfile({
    required String username,
    required String displayName,
  }) => _run(
    () async =>
        (await ref
                .read(profileRepositoryProvider)
                .createProfile(
                  uid: ref.read(currentUidProvider),
                  username: username,
                  displayName: displayName,
                ))
            .map((_) {}),
  );

  /// Guarda solo lo que cambió.
  Future<Result<void>> save({
    required AppUser original,
    required String displayName,
    required String username,
    required String bio,
    File? newPhoto,
    bool removePhoto = false,
  }) => _run(() async {
    final repo = ref.read(profileRepositoryProvider);
    final normalized = ProfileValidator.normalizeUsername(username);
    if (normalized != original.username) {
      final changed = await repo.changeUsername(original.uid, normalized);
      if (changed case Err(:final failure)) return Result.err(failure);
    }
    final nameChanged = displayName.trim() != original.displayName;
    final bioChanged = bio.trim() != original.bio;
    if (!nameChanged && !bioChanged && newPhoto == null && !removePhoto) {
      return const Result.ok(null);
    }
    return repo.updateProfile(
      original.uid,
      displayName: nameChanged ? displayName : null,
      bio: bioChanged ? bio : null,
      photo: newPhoto,
      removePhoto: removePhoto,
    );
  });
}

final profileControllerProvider = NotifierProvider<ProfileController, bool>(
  ProfileController.new,
);
