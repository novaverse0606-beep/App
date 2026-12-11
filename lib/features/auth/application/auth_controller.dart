import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/errors/result.dart';
import '../../notifications/application/notification_providers.dart';
import '../../presence/application/presence_providers.dart';
import '../../profile/application/profile_providers.dart';
import '../../profile/domain/app_user.dart';
import 'session.dart';

/// Acciones de autenticación. El estado indica si hay una en curso.
class AuthController extends Notifier<bool> {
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

  Future<Result<void>> signIn(String email, String password) => _run(
    () => ref
        .read(authRepositoryProvider)
        .signIn(email: email, password: password),
  );

  /// Registro completo: comprueba el username, crea la cuenta y el perfil.
  /// Si el perfil falla, la cuenta queda creada y el router lleva a
  /// "Completar perfil".
  Future<Result<void>> register({
    required String displayName,
    required String username,
    required String email,
    required String password,
  }) => _run(() async {
    final profiles = ref.read(profileRepositoryProvider);
    final available = await profiles.isUsernameAvailable(username);
    if (available case Err(:final failure)) return Result.err(failure);
    if (available.valueOrNull != true) {
      return const Result.err(
        ConflictFailure('Ese nombre de usuario ya está en uso.'),
      );
    }
    final created = await ref
        .read(authRepositoryProvider)
        .register(email: email, password: password);
    return switch (created) {
      Err(:final failure) => Result.err(failure),
      Ok(value: final uid) => (await profiles.createProfile(
        uid: uid,
        username: username,
        displayName: displayName,
      )).map((_) {}),
    };
  });

  Future<Result<void>> sendPasswordReset(String email) =>
      _run(() => ref.read(authRepositoryProvider).sendPasswordReset(email));

  Future<Result<void>> signOut() => _run(() async {
    final session = ref.read(sessionProvider);
    if (session case SessionReady(:final user)) {
      // Antes de cerrar sesión: después las reglas ya no dejan borrarlo.
      await ref.read(deviceRegistrarProvider).unregister(user.uid);
      await ref
          .read(presenceRepositoryProvider)
          .goOffline(user.uid)
          .catchError((_) {});
    }
    return ref.read(authRepositoryProvider).signOut();
  });

  Future<Result<void>> deleteAccount(String password) => _run(
    () => ref.read(authRepositoryProvider).deleteAccount(password: password),
  );
}

final authControllerProvider = NotifierProvider<AuthController, bool>(
  AuthController.new,
);

/// Validaciones de formularios de acceso.
abstract final class AuthValidator {
  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');
  static const minPassword = 8;

  static String? email(String? v) {
    final value = (v ?? '').trim();
    if (value.isEmpty) return 'Escribe tu correo.';
    if (!_email.hasMatch(value)) return 'Correo no válido.';
    return null;
  }

  static String? password(String? v) {
    final value = v ?? '';
    if (value.isEmpty) return 'Escribe tu contraseña.';
    if (value.length < minPassword) return 'Mínimo $minPassword caracteres.';
    return null;
  }

  /// Solo exige que no esté vacía (para iniciar sesión con cuentas antiguas).
  static String? passwordRequired(String? v) =>
      (v ?? '').isEmpty ? 'Escribe tu contraseña.' : null;

  static String? username(String? v) => ProfileValidator.username(v ?? '');

  static String? displayName(String? v) =>
      ProfileValidator.displayName(v ?? '');
}
