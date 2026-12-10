import 'dart:io';

import '../../../core/errors/result.dart';
import 'app_user.dart';

abstract interface class ProfileRepository {
  Stream<AppUser?> watchUser(String uid);

  Future<Result<AppUser?>> getUser(String uid);

  Future<Result<bool>> isUsernameAvailable(String username);

  /// Crea perfil + reserva de username en una transacción atómica.
  Future<Result<AppUser>> createProfile({
    required String uid,
    required String username,
    required String displayName,
  });

  Future<Result<void>> updateProfile(
    String uid, {
    String? displayName,
    String? bio,
    File? photo,
    bool removePhoto = false,
  });

  /// Libera el username anterior y reserva el nuevo (transacción).
  Future<Result<void>> changeUsername(String uid, String newUsername);

  /// Búsqueda por prefijo de username o nombre.
  Future<Result<List<AppUser>>> searchUsers(String query, {int limit = 20});
}
