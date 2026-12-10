import '../../../core/config/app_constants.dart';

/// Perfil público de un usuario (`users/{uid}`).
class AppUser {
  const AppUser({
    required this.uid,
    required this.username,
    required this.displayName,
    this.bio = '',
    this.photoUrl,
    this.createdAt,
  });

  final String uid;
  final String username;
  final String displayName;
  final String bio;
  final String? photoUrl;
  final DateTime? createdAt;

  /// Iniciales para el avatar cuando no hay foto.
  String get initials {
    final parts = displayName.trim().split(RegExp(r'\s+'))
      ..removeWhere((p) => p.isEmpty);
    if (parts.isEmpty) return username.isEmpty ? '?' : username[0].toUpperCase();
    final first = parts.first[0];
    final second = parts.length > 1 ? parts[1][0] : '';
    return (first + second).toUpperCase();
  }

  AppUser copyWith({
    String? username,
    String? displayName,
    String? bio,
    String? photoUrl,
    bool clearPhoto = false,
  }) =>
      AppUser(
        uid: uid,
        username: username ?? this.username,
        displayName: displayName ?? this.displayName,
        bio: bio ?? this.bio,
        photoUrl: clearPhoto ? null : (photoUrl ?? this.photoUrl),
        createdAt: createdAt,
      );

  @override
  bool operator ==(Object other) =>
      other is AppUser &&
      other.uid == uid &&
      other.username == username &&
      other.displayName == displayName &&
      other.bio == bio &&
      other.photoUrl == photoUrl &&
      other.createdAt == createdAt;

  @override
  int get hashCode =>
      Object.hash(uid, username, displayName, bio, photoUrl, createdAt);
}

/// Validaciones de perfil compartidas por formularios y repositorios.
/// Las mismas reglas se repiten en `firestore.rules`.
abstract final class ProfileValidator {
  static final _username = RegExp(r'^[a-z0-9_.]+$');

  static String normalizeUsername(String raw) => raw.trim().toLowerCase();

  /// Devuelve un mensaje de error o `null` si es válido.
  static String? username(String raw) {
    final value = normalizeUsername(raw);
    if (value.length < AppLimits.usernameMinLength) {
      return 'Mínimo ${AppLimits.usernameMinLength} caracteres.';
    }
    if (value.length > AppLimits.usernameMaxLength) {
      return 'Máximo ${AppLimits.usernameMaxLength} caracteres.';
    }
    if (!_username.hasMatch(value)) {
      return 'Solo letras, números, "_" y ".".';
    }
    if (value.startsWith('.') || value.endsWith('.') || value.contains('..')) {
      return 'No puede empezar/terminar con "." ni repetirlo.';
    }
    return null;
  }

  static String? displayName(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return 'Escribe tu nombre.';
    if (value.length > AppLimits.displayNameMaxLength) {
      return 'Máximo ${AppLimits.displayNameMaxLength} caracteres.';
    }
    return null;
  }

  static String? bio(String raw) => raw.trim().length > AppLimits.bioMaxLength
      ? 'Máximo ${AppLimits.bioMaxLength} caracteres.'
      : null;
}
