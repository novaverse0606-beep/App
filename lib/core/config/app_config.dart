/// Configuración de compilación leída con `--dart-define`.
class AppConfig {
  const AppConfig({
    required this.useEmulators,
    required this.emulatorHost,
    this.demoProject = false,
    this.askEmulatorHost = false,
  });

  /// Lee la configuración de los `--dart-define` de compilación.
  factory AppConfig.fromEnvironment() => const AppConfig(
    useEmulators: bool.fromEnvironment('USE_EMULATORS'),
    emulatorHost: String.fromEnvironment(
      'EMULATOR_HOST',
      defaultValue: '10.0.2.2',
    ),
    askEmulatorHost: bool.fromEnvironment('ASK_EMULATOR_HOST'),
  );

  /// Conectar a Firebase Emulator Suite en lugar de producción.
  final bool useEmulators;

  /// Host de los emuladores (`10.0.2.2` = PC anfitrión desde el emulador Android).
  final String emulatorHost;

  /// Proyecto de demostración (emuladores sin `flutterfire configure`): no hay
  /// push reales ni informes de fallos.
  final bool demoProject;

  /// APK de pruebas: la dirección del PC con los emuladores se pide al
  /// abrir la app en lugar de fijarla al compilar.
  final bool askEmulatorHost;

  AppConfig copyWith({bool? demoProject, String? emulatorHost}) => AppConfig(
    useEmulators: useEmulators,
    emulatorHost: emulatorHost ?? this.emulatorHost,
    demoProject: demoProject ?? this.demoProject,
    askEmulatorHost: askEmulatorHost,
  );
}
