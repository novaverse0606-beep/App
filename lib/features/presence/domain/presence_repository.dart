import 'user_presence.dart';

abstract interface class PresenceRepository {
  /// Marca al usuario en línea y registra `onDisconnect` (RTDB).
  Future<void> goOnline(String uid);

  Future<void> goOffline(String uid);

  Stream<UserPresence> watchPresence(String uid);
}
