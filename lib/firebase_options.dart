// ARCHIVO PROVISIONAL.
// Ejecuta `flutterfire configure` (ver docs/FIREBASE_SETUP.md) para
// reemplazarlo por la configuración real de tu proyecto Firebase.
import 'package:firebase_core/firebase_core.dart';

class FirebaseNotConfiguredException implements Exception {
  const FirebaseNotConfiguredException();

  @override
  String toString() =>
      'Firebase no está configurado. Ejecuta `flutterfire configure`.';
}

abstract final class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform =>
      throw const FirebaseNotConfiguredException();
}
