import 'package:material_ui/material_ui.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/app_tokens.dart';
import '../shared/widgets/zync_logo.dart';

/// Se muestra cuando Firebase no está configurado o no pudo iniciarse.
/// Es la alternativa honesta a arrancar con datos falsos.
class ConfigurationErrorApp extends StatelessWidget {
  const ConfigurationErrorApp({super.key, required this.details});

  final String details;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      home: Builder(
        builder: (context) {
          final text = Theme.of(context).textTheme;
          return Scaffold(
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const ZyncMark(size: 56),
                    const SizedBox(height: AppSpacing.xl),
                    Text('Configuración pendiente', style: text.headlineSmall),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'La app necesita un proyecto Firebase. Sigue los pasos de '
                      'docs/FIREBASE_SETUP.md y vuelve a compilar.',
                      style: text.bodyLarge!.copyWith(
                        color: AppColors.greyLight,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: const BoxDecoration(
                        color: AppColors.greyDark,
                        borderRadius: AppRadius.mdAll,
                      ),
                      child: Text(
                        details,
                        style: text.bodySmall!.copyWith(
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
