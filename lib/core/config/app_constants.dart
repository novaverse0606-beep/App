/// Límites de dominio compartidos por cliente, reglas de seguridad y tests.
/// Si cambias alguno, actualiza también `firestore.rules` / `storage.rules`.
abstract final class AppLimits {
  static const usernameMinLength = 3;
  static const usernameMaxLength = 24;
  static const displayNameMaxLength = 50;
  static const bioMaxLength = 160;
  static const messageMaxLength = 4000;
  static const maxKeywordsPerMessage = 30;
  static const maxGroupMembers = 256;
  static const imageMaxBytes = 15 * 1024 * 1024;
  static const fileMaxBytes = 50 * 1024 * 1024;
  static const voiceMaxBytes = 10 * 1024 * 1024;
  static const voiceMaxDuration = Duration(minutes: 15);
  static const typingTimeout = Duration(seconds: 6);
  static const storyLifetime = Duration(hours: 24);
}

abstract final class AppStrings {
  static const appName = 'Zync';

  /// Debe coincidir con `version` de pubspec.yaml (se guarda con cada
  /// dispositivo para diagnosticar problemas de notificaciones).
  static const appVersion = '0.1.0+1';
}
