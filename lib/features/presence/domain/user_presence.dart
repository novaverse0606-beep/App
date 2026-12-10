/// Estado de conexión (`presence/{uid}`), escrito por Cloud Functions.
class UserPresence {
  const UserPresence({required this.online, this.lastSeen});

  static const unknown = UserPresence(online: false);

  final bool online;

  /// `null` si el usuario oculta su última conexión.
  final DateTime? lastSeen;
}
