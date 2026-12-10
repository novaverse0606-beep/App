import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/configuration_error_app.dart';
import 'core/config/app_config.dart';
import 'core/firebase/firebase_providers.dart';
import 'firebase_options.dart';

/// Inicializa servicios y lanza la app. Si Firebase no está configurado se
/// muestra una pantalla con instrucciones en lugar de usar datos falsos.
Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.fromEnvironment();
  _registerFontLicense();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    if (config.useEmulators) await _connectEmulators(config.emulatorHost);
  } on FirebaseNotConfiguredException catch (e) {
    runApp(ConfigurationErrorApp(details: e.toString()));
    return;
  } catch (e, st) {
    debugPrint('Error al iniciar Firebase: $e\n$st');
    runApp(ConfigurationErrorApp(details: e.toString()));
    return;
  }

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    // Etapa 9: enviar a Crashlytics.
  };

  runApp(
    ProviderScope(
      overrides: [appConfigProvider.overrideWithValue(config)],
      child: const ZyncApp(),
    ),
  );
}

Future<void> _connectEmulators(String host) async {
  await FirebaseAuth.instance.useAuthEmulator(host, 9099);
  FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
  await FirebaseStorage.instance.useStorageEmulator(host, 9199);
  FirebaseDatabase.instance.useDatabaseEmulator(host, 9000);
  FirebaseFunctions.instance.useFunctionsEmulator(host, 5001);
  debugPrint('Conectado a Firebase Emulator Suite en $host');
}

/// Inter se distribuye bajo SIL Open Font License: se muestra en "Licencias".
void _registerFontLicense() {
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/inter/OFL.txt');
    yield LicenseEntryWithLineBreaks(['Inter'], text);
  });
}
