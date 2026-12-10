import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/config/app_constants.dart';
import '../core/theme/app_theme.dart';
import '../features/presence/presentation/presence_observer.dart';
import 'router/app_router.dart';

/// Raíz de la aplicación.
class ZyncApp extends ConsumerWidget {
  const ZyncApp({super.key});

  static const supportedLocales = [Locale('es'), Locale('en')];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: AppStrings.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.dark,
      routerConfig: ref.watch(routerProvider),
      // Español primero: es el idioma por defecto si el del sistema no está.
      supportedLocales: supportedLocales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: AppTheme.systemOverlay,
        child: PresenceObserver(child: child ?? const SizedBox.shrink()),
      ),
    );
  }
}
