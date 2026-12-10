import '../../features/auth/application/session.dart';
import 'app_routes.dart';

/// Decide a dónde llevar al usuario según la sesión. Función pura: probada
/// en `test/app/session_redirect_test.dart`.
///
/// - Hasta que termine el splash, se queda en el splash.
/// - Sin sesión: solo pantallas públicas (login, registro, recuperar).
/// - Cuenta sin perfil: completar perfil.
/// - Sesión lista: fuera de las pantallas de acceso, a Chats.
/// - Cargando: no se mueve (evita parpadeos al iniciar sesión).
String? sessionRedirect({
  required SessionStatus session,
  required String location,
  required bool splashDone,
}) {
  final onSplash = location == AppRoutes.splash;
  if (!splashDone) return onSplash ? null : AppRoutes.splash;

  return switch (session) {
    SessionLoading() => null,
    SignedOut() => AppRoutes.public.contains(location) ? null : AppRoutes.login,
    NeedsProfile() =>
      location == AppRoutes.completeProfile ? null : AppRoutes.completeProfile,
    SessionReady() =>
      onSplash ||
              location == AppRoutes.completeProfile ||
              AppRoutes.public.contains(location)
          ? AppRoutes.chats
          : null,
  };
}
