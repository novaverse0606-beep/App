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
  static const newGroup = '/chats/new/group';
  static const newChannel = '/chats/new/channel';
  static const exploreChannels = '/chats/channels';
  static String chat(String chatId) => '/chat/$chatId';
  static String chatSearch(String chatId) => '/chat/$chatId/search';
  static String chatInfo(String chatId) => '/chat/$chatId/info';
  static String editGroup(String chatId) => '/chat/$chatId/info/edit';
  static String addMembers(String chatId) => '/chat/$chatId/info/add';
  static String user(String uid) => '/user/$uid';
  static const contacts = '/contacts';
  static const addContact = '/contacts/add';
  static const stories = '/stories';
  static const newTextStory = '/stories/new/text';
  static const newImageStory = '/stories/new/image';
  static String viewStories(String authorId) => '/stories/view/$authorId';
  static const activity = '/activity';
  static const profile = '/profile';
  static const editProfile = '/profile/edit';
  static const settings = '/settings';
  static const aiSettings = '/settings/ai';
  static const aiMemories = '/settings/ai/memories';
  static const assistant = '/assistant';

  /// Accesibles sin sesión.
  static const public = {login, register, forgotPassword};
}
