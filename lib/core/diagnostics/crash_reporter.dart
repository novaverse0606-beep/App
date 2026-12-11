import 'dart:async';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Informes de fallos. La interfaz permite probar sin Firebase y cambiar de
/// servicio sin tocar el resto de la app.
abstract interface class CrashReporter {
  /// Activa o desactiva el envío (persistente en el dispositivo).
  Future<void> setEnabled(bool enabled);

  Future<void> record(Object error, StackTrace? stack, {bool fatal = false});
}

/// Crashlytics. No asocia los informes a la cuenta del usuario (no se llama
/// a `setUserIdentifier`): solo llevan dispositivo, versión y traza.
class FirebaseCrashReporter implements CrashReporter {
  FirebaseCrashReporter(this._crashlytics);

  final FirebaseCrashlytics _crashlytics;

  @override
  Future<void> setEnabled(bool enabled) =>
      _crashlytics.setCrashlyticsCollectionEnabled(enabled);

  @override
  Future<void> record(Object error, StackTrace? stack, {bool fatal = false}) =>
      _crashlytics.recordError(error, stack, fatal: fatal);
}

/// Sin envío (emuladores, depuración o plataformas sin Crashlytics).
class DebugCrashReporter implements CrashReporter {
  const DebugCrashReporter();

  @override
  Future<void> setEnabled(bool enabled) async {}

  @override
  Future<void> record(
    Object error,
    StackTrace? stack, {
    bool fatal = false,
  }) async => debugPrint('Error${fatal ? ' fatal' : ''}: $error\n$stack');
}

/// Se sustituye en `bootstrap` por el reporter real.
final crashReporterProvider = Provider<CrashReporter>(
  (ref) => const DebugCrashReporter(),
);

/// Preferencia del usuario (por defecto activado; se puede desactivar en
/// Ajustes → Privacidad).
abstract final class CrashReportPreference {
  static const _key = 'zync.crashReports';

  static Future<bool> load() async =>
      await SharedPreferencesAsync().getBool(_key) ?? true;

  static Future<void> save(bool enabled) =>
      SharedPreferencesAsync().setBool(_key, enabled);
}

class CrashReportsController extends AsyncNotifier<bool> {
  @override
  Future<bool> build() => CrashReportPreference.load();

  Future<void> set(bool enabled) async {
    state = AsyncData(enabled);
    await ref.read(crashReporterProvider).setEnabled(enabled);
    await CrashReportPreference.save(enabled);
  }
}

final crashReportsProvider =
    AsyncNotifierProvider<CrashReportsController, bool>(
      CrashReportsController.new,
    );

/// Conecta los manejadores globales de errores de Flutter y de Dart.
void installErrorHandlers(CrashReporter reporter) {
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    unawaited(reporter.record(details.exception, details.stack, fatal: true));
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    unawaited(reporter.record(error, stack, fatal: true));
    return true;
  };
}
