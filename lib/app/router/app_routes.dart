/// Rutas de la aplicación.
abstract final class AppRoutes {
  static const splash = '/splash';
  static const login = '/login';
  static const register = '/register';
  static const forgotPassword = '/forgot-password';
  static const completeProfile = '/complete-profile';

  static const chats = '/chats';
  static const contacts = '/contacts';
  static const stories = '/stories';
  static const activity = '/activity';
  static const profile = '/profile';
  static const editProfile = '/profile/edit';
  static const settings = '/settings';

  /// Accesibles sin sesión.
  static const public = {login, register, forgotPassword};
}
