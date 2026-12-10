import 'package:firebase_auth/firebase_auth.dart';

import '../errors/app_failure.dart';

/// Traduce excepciones de Firebase a [AppFailure] con mensajes en español.
AppFailure mapFirebaseError(Object error) {
  if (error is AppFailure) return error;
  if (error is FirebaseAuthException) return _mapAuth(error);
  if (error is FirebaseException) {
    return switch (error.code) {
      'permission-denied' || 'unauthorized' => PermissionFailure(
          'No tienes permiso para realizar esta acción.', error),
      'not-found' || 'object-not-found' => const NotFoundFailure(),
      'unavailable' || 'deadline-exceeded' || 'network-request-failed' =>
        NetworkFailure(cause: error),
      'already-exists' => const ConflictFailure('Este elemento ya existe.'),
      _ => UnexpectedFailure(cause: error),
    };
  }
  return UnexpectedFailure(cause: error);
}

AppFailure _mapAuth(FirebaseAuthException e) => switch (e.code) {
      'invalid-email' =>
        AuthFailure('El correo electrónico no es válido.', cause: e),
      'user-disabled' => AuthFailure('Esta cuenta fue deshabilitada.', cause: e),
      'user-not-found' ||
      'wrong-password' ||
      'invalid-credential' ||
      'INVALID_LOGIN_CREDENTIALS' =>
        AuthFailure('Correo o contraseña incorrectos.', cause: e),
      'email-already-in-use' =>
        AuthFailure('Ya existe una cuenta con este correo.', cause: e),
      'weak-password' => AuthFailure(
          'La contraseña es demasiado débil (mínimo 8 caracteres).', cause: e),
      'too-many-requests' => AuthFailure(
          'Demasiados intentos. Espera unos minutos e inténtalo de nuevo.',
          cause: e),
      'requires-recent-login' => AuthFailure(
          'Por seguridad, vuelve a iniciar sesión para continuar.', cause: e),
      'network-request-failed' => NetworkFailure(cause: e),
      _ => AuthFailure('No se pudo completar la autenticación.', cause: e),
    };
