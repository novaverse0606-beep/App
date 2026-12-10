import '../../../core/errors/result.dart';

/// Quién ve la "última conexión". `nobody` también oculta "en línea".
enum LastSeenVisibility { everyone, nobody }

class PrivacySettings {
  const PrivacySettings({this.lastSeen = LastSeenVisibility.everyone});

  static const defaults = PrivacySettings();

  final LastSeenVisibility lastSeen;

  PrivacySettings copyWith({LastSeenVisibility? lastSeen}) =>
      PrivacySettings(lastSeen: lastSeen ?? this.lastSeen);
}

/// Ajustes privados (`users/{uid}/private/settings`).
abstract interface class SettingsRepository {
  Stream<PrivacySettings> watchPrivacy(String uid);

  Future<Result<void>> savePrivacy(String uid, PrivacySettings settings);
}
