import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry, kReleaseMode;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/configuration_error_app.dart';
import 'app/emulator_host_app.dart';
import 'core/config/app_config.dart';
import 'core/diagnostics/crash_reporter.dart';
import 'core/firebase/emulators.dart';
import 'core/firebase/firebase_providers.dart';
import 'core/firebase/firebase_setup.dart';
import 'features/notifications/data/background_handler.dart';

/// Inicializa servicios y lanza la app. Si Firebase no está configurado se
/// muestra una pantalla con instrucciones en lugar de usar datos falsos.
Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  var config = AppConfig.fromEnvironment();
  _registerFontLicense();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  if (config.useEmulators && config.askEmulatorHost) {
    config = config.copyWith(emulatorHost: await askForEmulatorHost());
  }

  try {
    final (options, demo) = resolveFirebaseOptions(config);
    config = config.copyWith(demoProject: demo);
    await Firebase.initializeApp(options: options);
    if (config.useEmulators) {
      await connectFirebaseEmulators(config.emulatorHost);
    }
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  } on FirebaseNotConfiguredException catch (e) {
    runApp(ConfigurationErrorApp(details: e.toString()));
    return;
  } catch (e, st) {
    debugPrint('Error al iniciar Firebase: $e\n$st');
    runApp(ConfigurationErrorApp(details: e.toString()));
    return;
  }

  // Crashlytics solo en compilaciones de producción contra Firebase real.
  final CrashReporter reporter = kReleaseMode && !config.useEmulators
      ? FirebaseCrashReporter(FirebaseCrashlytics.instance)
      : const DebugCrashReporter();
  installErrorHandlers(reporter);
  unawaited(
    CrashReportPreference.load()
        .then(reporter.setEnabled)
        .catchError((Object e) => debugPrint('Crashlytics: $e')),
  );

  runApp(
    ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(config),
        crashReporterProvider.overrideWithValue(reporter),
      ],
      child: const ZyncApp(),
    ),
  );
}

/// Inter se distribuye bajo SIL Open Font License: se muestra en "Licencias".
void _registerFontLicense() {
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/inter/OFL.txt');
    yield LicenseEntryWithLineBreaks(['Inter'], text);
  });
}
