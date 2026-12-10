import '../../../core/errors/result.dart';

/// Autenticación con correo y contraseña.
abstract interface class AuthRepository {
  /// uid del usuario autenticado, o `null`.
  Stream<String?> authStateChanges();

  String? get currentUid;

  String? get currentEmail;

  Future<Result<void>> signIn({
    required String email,
    required String password,
  });

  /// Crea la cuenta y devuelve el uid.
  Future<Result<String>> register({
    required String email,
    required String password,
  });

  Future<Result<void>> sendPasswordReset(String email);

  Future<Result<void>> signOut();

  /// Reautentica y elimina cuenta y datos (Cloud Function `deleteAccount`).
  Future<Result<void>> deleteAccount({required String password});
}
