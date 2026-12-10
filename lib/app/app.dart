import 'package:material_ui/material_ui.dart';

import '../core/config/app_constants.dart';
import '../core/theme/app_colors.dart';

/// Raíz de la aplicación. En la Etapa 2 se incorporan el tema completo y el
/// router; en la Etapa 3 el flujo de autenticación.
class ZyncApp extends StatelessWidget {
  const ZyncApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppStrings.appName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: AppColors.black,
        colorScheme: const ColorScheme.dark(
          primary: AppColors.lime,
          surface: AppColors.blackSecondary,
        ),
      ),
      home: const Scaffold(
        body: Center(
          child: Text(
            AppStrings.appName,
            style: TextStyle(
              color: AppColors.lime,
              fontSize: 40,
              fontWeight: FontWeight.w700,
              letterSpacing: 2,
            ),
          ),
        ),
      ),
    );
  }
}
