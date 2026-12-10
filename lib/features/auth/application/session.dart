import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../../profile/application/profile_providers.dart';
import '../../profile/domain/app_user.dart';
import '../data/firebase_auth_repository.dart';
import '../domain/auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => FirebaseAuthRepository(
    ref.watch(firebaseAuthProvider),
    ref.watch(cloudFunctionsProvider),
  ),
);

/// uid del usuario autenticado (o `null`).
final authStateProvider = StreamProvider<String?>(
  (ref) => ref.watch(authRepositoryProvider).authStateChanges(),
);

/// Perfil del usuario autenticado en tiempo real.
final currentUserProvider = StreamProvider<AppUser?>((ref) {
  final uid = ref.watch(authStateProvider).value;
  if (uid == null) return Stream.value(null);
  return ref.watch(profileRepositoryProvider).watchUser(uid);
});

/// Estado de la sesión que decide la navegación.
sealed class SessionStatus {
  const SessionStatus();
}

/// Aún no se sabe (arranque o cargando perfil).
class SessionLoading extends SessionStatus {
  const SessionLoading();
}

class SignedOut extends SessionStatus {
  const SignedOut();
}

/// Cuenta creada pero sin perfil (p. ej. falló la reserva del username).
class NeedsProfile extends SessionStatus {
  const NeedsProfile(this.uid);
  final String uid;
}

class SessionReady extends SessionStatus {
  const SessionReady(this.user);
  final AppUser user;
}

final sessionProvider = Provider<SessionStatus>((ref) {
  final auth = ref.watch(authStateProvider);
  if (auth.isLoading && !auth.hasValue) return const SessionLoading();
  final uid = auth.value;
  if (uid == null) return const SignedOut();
  final profile = ref.watch(currentUserProvider);
  // Un perfil en caché sigue siendo válido mientras llega la actualización.
  if (profile.hasValue) {
    final user = profile.value;
    if (user != null && user.uid == uid) return SessionReady(user);
    if (user == null && !profile.isLoading) return NeedsProfile(uid);
  }
  if (profile.hasError) return NeedsProfile(uid);
  return const SessionLoading();
});

/// uid del usuario con sesión lista. Lanza si no hay sesión: solo se usa en
/// pantallas protegidas por el router.
final currentUidProvider = Provider<String>((ref) {
  final session = ref.watch(sessionProvider);
  return switch (session) {
    SessionReady(:final user) => user.uid,
    NeedsProfile(:final uid) => uid,
    _ => throw StateError('No hay sesión activa'),
  };
});
