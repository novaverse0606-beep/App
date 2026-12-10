import 'package:material_ui/material_ui.dart';

import '../core/theme/app_colors.dart';

/// Se muestra cuando Firebase no está configurado o no pudo iniciarse.
class ConfigurationErrorApp extends StatelessWidget {
  const ConfigurationErrorApp({super.key, required this.details});

  final String details;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: AppColors.black,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.cloud_off_rounded,
                    color: AppColors.lime, size: 48),
                const SizedBox(height: 24),
                const Text(
                  'Configuración pendiente',
                  style: TextStyle(
                      color: AppColors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                const Text(
                  'La app necesita un proyecto Firebase. Sigue los pasos de '
                  'docs/FIREBASE_SETUP.md y vuelve a compilar.',
                  style: TextStyle(color: AppColors.greyLight, fontSize: 15),
                ),
                const SizedBox(height: 16),
                Text(details,
                    style: const TextStyle(
                        color: AppColors.greyLight,
                        fontSize: 12,
                        fontFamily: 'monospace')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
