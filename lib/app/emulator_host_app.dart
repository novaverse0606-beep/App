import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/app_tokens.dart';
import '../shared/widgets/app_button.dart';
import '../shared/widgets/app_text_field.dart';
import '../shared/widgets/zync_logo.dart';

/// Comprueba si en [host] responden los emuladores de Firebase.
typedef EmulatorProbe = Future<bool> Function(String host);

/// Dirección del PC con los emuladores, guardada en el dispositivo.
abstract final class EmulatorHostStore {
  static const _key = 'zync.emulatorHost';

  static Future<String?> load() => SharedPreferencesAsync().getString(_key);

  static Future<void> save(String host) =>
      SharedPreferencesAsync().setString(_key, host);
}

/// Pregunta al emulador de Auth (puerto 9099): cualquier respuesta HTTP
/// significa que los emuladores están ahí.
Future<bool> probeEmulators(String host) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
  try {
    final request = await client.getUrl(Uri.http('$host:9099', '/'));
    final response = await request.close().timeout(const Duration(seconds: 4));
    await response.drain<void>();
    return true;
  } catch (_) {
    return false;
  } finally {
    client.close(force: true);
  }
}

/// Dirección IPv4 (192.168.1.20) o nombre de equipo (mi-pc.local).
bool isValidHost(String host) =>
    RegExp(r'^(\d{1,3}\.){3}\d{1,3}$').hasMatch(host)
    ? host.split('.').every((p) => int.parse(p) <= 255)
    : RegExp(r'^[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?(\.[a-zA-Z0-9-]+)*$')
          .hasMatch(host);

/// Solo en el APK de pruebas: pide la dirección del PC donde corren los
/// emuladores antes de iniciar Firebase (los SDK no pueden cambiarla después).
class EmulatorHostApp extends StatelessWidget {
  const EmulatorHostApp({
    super.key,
    required this.initialHost,
    required this.onConnected,
    this.probe = probeEmulators,
  });

  final String? initialHost;
  final ValueChanged<String> onConnected;
  final EmulatorProbe probe;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark,
    home: EmulatorHostScreen(
      initialHost: initialHost,
      onConnected: onConnected,
      probe: probe,
    ),
  );
}

class EmulatorHostScreen extends StatefulWidget {
  const EmulatorHostScreen({
    super.key,
    required this.initialHost,
    required this.onConnected,
    required this.probe,
  });

  final String? initialHost;
  final ValueChanged<String> onConnected;
  final EmulatorProbe probe;

  @override
  State<EmulatorHostScreen> createState() => _EmulatorHostScreenState();
}

class _EmulatorHostScreenState extends State<EmulatorHostScreen> {
  late final _controller = TextEditingController(text: widget.initialHost);
  bool _checking = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final host = _controller.text.trim();
    if (!isValidHost(host)) {
      setState(
        () => _error = 'Escribe la IP de tu ordenador, p. ej. 192.168.1.20',
      );
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    final ok = await widget.probe(host);
    if (!mounted) return;
    if (ok) {
      widget.onConnected(host);
      return;
    }
    setState(() {
      _checking = false;
      _error =
          'No hay emuladores en $host. Comprueba que están arrancados, que el '
          'teléfono está en la misma wifi y que el cortafuegos los permite.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          children: [
            const SizedBox(height: AppSpacing.xxl),
            const ZyncMark(size: 56),
            const SizedBox(height: AppSpacing.xl),
            Text('Versión de pruebas', style: text.headlineSmall),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Esta versión usa los emuladores de Firebase de tu ordenador. '
              'Escribe su dirección IP en tu wifi (en Windows: ipconfig → '
              '«Dirección IPv4»; en Mac: Ajustes → Wi-Fi → Detalles).',
              style: text.bodyLarge!.copyWith(color: AppColors.greyLight),
            ),
            const SizedBox(height: AppSpacing.xl),
            AppTextField(
              controller: _controller,
              label: 'IP del ordenador',
              hint: '192.168.1.20',
              prefixIcon: Icons.computer_outlined,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.go,
              onSubmitted: (_) => _connect(),
              enabled: !_checking,
            ),
            if (_error case final error?) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                error,
                style: text.bodyMedium!.copyWith(color: AppColors.danger),
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            AppButton(
              label: 'Conectar',
              isLoading: _checking,
              onPressed: _checking ? null : _connect,
            ),
          ],
        ),
      ),
    );
  }
}

/// Muestra la pantalla y devuelve la dirección cuando los emuladores responden.
Future<String> askForEmulatorHost() async {
  final done = Completer<String>();
  final saved = await EmulatorHostStore.load();
  runApp(EmulatorHostApp(initialHost: saved, onConnected: done.complete));
  final host = await done.future;
  await EmulatorHostStore.save(host);
  return host;
}
