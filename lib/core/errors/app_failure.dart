/// Error de la aplicación con un mensaje apto para mostrar al usuario.
///
/// Las capas `data` traducen excepciones de Firebase/plataforma a estas
/// clases; la UI nunca ve excepciones crudas.
sealed class AppFailure {
  const AppFailure(this.message, {this.cause});

  /// Mensaje en español para el usuario.
  final String message;

  /// Excepción original (para logs), nunca se muestra.
  final Object? cause;

  @override
  String toString() =>
      '$runtimeType: $message${cause == null ? '' : ' ($cause)'}';
}

class NetworkFailure extends AppFailure {
  const NetworkFailure({super.cause})
    : super('Sin conexión. Revisa tu red e inténtalo de nuevo.');
}

class AuthFailure extends AppFailure {
  const AuthFailure(super.message, {super.cause});
}

class PermissionFailure extends AppFailure {
  const PermissionFailure([
    super.message = 'No tienes permiso para realizar esta acción.',
    Object? cause,
  ]) : super(cause: cause);
}

class NotFoundFailure extends AppFailure {
  const NotFoundFailure([super.message = 'No se encontró el elemento.']);
}

class ValidationFailure extends AppFailure {
  const ValidationFailure(super.message);
}

class ConflictFailure extends AppFailure {
  const ConflictFailure(super.message);
}

class UnexpectedFailure extends AppFailure {
  const UnexpectedFailure({super.cause})
    : super('Ocurrió un error inesperado. Inténtalo de nuevo.');
}
