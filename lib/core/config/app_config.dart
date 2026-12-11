/// Configuración de compilación leída con `--dart-define`.
class AppConfig {
  const AppConfig({
    required this.useEmulators,
    required this.emulatorHost,
    this.demoProject = false,
  });

  /// Lee la configuración de los `--dart-define` de compilación.
  factory AppConfig.fromEnvironment() => const AppConfig(
    useEmulators: bool.fromEnvironment('USE_EMULATORS'),
    emulatorHost: String.fromEnvironment(
      'EMULATOR_HOST',
      defaultValue: '10.0.2.2',
    ),
  );

  /// Conectar a Firebase Emulator Suite en lugar de producción.
  final bool useEmulators;

  /// Host de los emuladores (`10.0.2.2` = PC anfitrión desde el emulador Android).
  final String emulatorHost;

  /// Proyecto de demostración (emuladores sin `flutterfire configure`): no hay
  /// push reales ni informes de fallos.
  final bool demoProject;

  AppConfig withDemoProject(bool demo) => AppConfig(
    useEmulators: useEmulators,
    emulatorHost: emulatorHost,
    demoProject: demo,
  );
}
