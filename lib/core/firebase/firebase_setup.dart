import 'package:firebase_core/firebase_core.dart';

import '../../firebase_options.dart';
import '../config/app_config.dart';

/// Firebase no está configurado (todavía no se ejecutó `flutterfire
/// configure`). Vive aquí, y no en `firebase_options.dart`, porque ese archivo
/// se regenera al configurar el proyecto.
class FirebaseNotConfiguredException implements Exception {
  const FirebaseNotConfiguredException();

  @override
  String toString() =>
      'Firebase no está configurado. Ejecuta `flutterfire configure`.';
}

/// Proyecto de demostración para probar la app **solo con emuladores**, sin
/// crear un proyecto de Firebase. Los valores no son credenciales reales:
/// únicamente cumplen el formato que exigen los SDK nativos. El id empieza
/// por `demo-`, así que los emuladores nunca contactan con producción.
abstract final class DemoFirebaseOptions {
  static const projectId = 'demo-zync';

  static const options = FirebaseOptions(
    apiKey: 'AIzaDemoKeyForLocalEmulatorsOnly0000000',
    appId: '1:000000000000:android:0000000000000000',
    messagingSenderId: '000000000000',
    projectId: projectId,
    // Mismo espacio de nombres de RTDB que usan las Functions del emulador.
    databaseURL: 'https://$projectId.firebaseio.com',
    storageBucket: '$projectId.appspot.com',
  );
}

/// Opciones de Firebase para esta compilación y si son las de demostración.
///
/// Sin `flutterfire configure`: con `USE_EMULATORS=true` se usa el proyecto de
/// demostración; sin emuladores se lanza [FirebaseNotConfiguredException]
/// (la app muestra cómo configurarlo en lugar de usar datos falsos).
(FirebaseOptions, bool) resolveFirebaseOptions(AppConfig config) {
  try {
    return (DefaultFirebaseOptions.currentPlatform, false);
  } on FirebaseNotConfiguredException {
    if (config.useEmulators) return (DemoFirebaseOptions.options, true);
    rethrow;
  }
}
