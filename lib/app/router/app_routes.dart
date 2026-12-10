/// Rutas de la aplicación.
abstract final class AppRoutes {
  static const splash = '/splash';
  static const login = '/login';
  static const register = '/register';
  static const forgotPassword = '/forgot-password';
  static const completeProfile = '/complete-profile';

  static const chats = '/chats';
  static const newChat = '/chats/new';
  static const archivedChats = '/chats/archived';
  static const starredMessages = '/chats/starred';
  static String chat(String chatId) => '/chat/$chatId';
  static String chatSearch(String chatId) => '/chat/$chatId/search';
  static const contacts = '/contacts';
  static const stories = '/stories';
  static const activity = '/activity';
  static const profile = '/profile';
  static const editProfile = '/profile/edit';
  static const settings = '/settings';

  /// Accesibles sin sesión.
  static const public = {login, register, forgotPassword};
}
