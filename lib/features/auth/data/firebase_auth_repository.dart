import 'package:cloud_functions/cloud_functions.dart' hide Result;
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/firebase/firebase_error_mapper.dart';
import '../domain/auth_repository.dart';

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository(this._auth, this._functions);

  final FirebaseAuth _auth;
  final FirebaseFunctions _functions;

  @override
  Stream<String?> authStateChanges() =>
      _auth.authStateChanges().map((user) => user?.uid);

  @override
  String? get currentUid => _auth.currentUser?.uid;

  @override
  String? get currentEmail => _auth.currentUser?.email;

  @override
  Future<Result<void>> signIn({
    required String email,
    required String password,
  }) => guard(
    () => _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    ),
    mapError: mapFirebaseError,
  );

  @override
  Future<Result<String>> register({
    required String email,
    required String password,
  }) => guard(() async {
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    return cred.user!.uid;
  }, mapError: mapFirebaseError);

  @override
  Future<Result<void>> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
      return const Result.ok(null);
    } on FirebaseAuthException catch (e) {
      // Por privacidad no se revela si el correo tiene cuenta.
      if (e.code == 'user-not-found') return const Result.ok(null);
      return Result.err(mapFirebaseError(e));
    } catch (e) {
      return Result.err(mapFirebaseError(e));
    }
  }

  @override
  Future<Result<void>> signOut() =>
      guard(_auth.signOut, mapError: mapFirebaseError);

  @override
  Future<Result<void>> deleteAccount({required String password}) =>
      guard(() async {
        final user = _auth.currentUser;
        if (user == null || user.email == null) {
          throw const AuthFailure('No hay una sesión activa.');
        }
        // La Cloud Function exige un inicio de sesión reciente.
        await user.reauthenticateWithCredential(
          EmailAuthProvider.credential(email: user.email!, password: password),
        );
        await user.getIdToken(true);
        await _functions.httpsCallable('deleteAccount').call<void>();
        await _auth.signOut();
      }, mapError: _mapDeleteError);

  static AppFailure _mapDeleteError(Object e) {
    if (e is FirebaseFunctionsException) {
      return switch (e.code) {
        'unauthenticated' || 'permission-denied' => const AuthFailure(
          'Por seguridad, vuelve a escribir tu contraseña.',
        ),
        'unavailable' => NetworkFailure(cause: e),
        _ => UnexpectedFailure(cause: e),
      };
    }
    return mapFirebaseError(e);
  }
}
