import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zync/app/app.dart';
import 'package:zync/app/configuration_error_app.dart';
import 'package:zync/app/shell/home_shell.dart';
import 'package:zync/core/theme/app_colors.dart';
import 'package:zync/core/theme/app_theme.dart';
import 'package:zync/features/splash/presentation/splash_screen.dart';

import '../fakes.dart';

void main() {
  testWidgets('pantalla de configuración pendiente', (tester) async {
    await tester.pumpWidget(
      const ConfigurationErrorApp(details: 'detalle técnico'),
    );
    expect(find.text('Configuración pendiente'), findsOneWidget);
    expect(find.text('detalle técnico'), findsOneWidget);
  });

  test('tema: paleta e Inter', () {
    final theme = AppTheme.dark;
    expect(theme.colorScheme.primary, AppColors.lime);
    expect(theme.scaffoldBackgroundColor, AppColors.black);
    expect(theme.textTheme.bodyLarge!.fontFamily, 'Inter');
    expect(theme.brightness, Brightness.dark);
  });

  group('navegación', () {
    Future<void> launch(WidgetTester tester) async {
      final backend = await TestBackend.signedInWithProfile();
      await tester.pumpWidget(
        ProviderScope(overrides: backend.overrides, child: const ZyncApp()),
      );
      expect(find.byType(SplashScreen), findsOneWidget);
      await tester.pump(SplashScreen.duration);
      await tester.pumpAndSettle();
    }

    testWidgets('splash → Chats y cambio de pestañas', (tester) async {
      await launch(tester);
      expect(find.byType(HomeShell), findsOneWidget);
      expect(find.text('Aún no hay conversaciones'), findsOneWidget);

      for (final (tab, title) in [
        ('Contactos', 'Sin contactos todavía'),
        ('Historias', 'No hay historias'),
        ('Actividad', 'Todo al día'),
        ('Perfil', '@ana'),
        ('Chats', 'Aún no hay conversaciones'),
      ]) {
        await tester.tap(
          find
              .descendant(of: find.byType(HomeShell), matching: find.text(tab))
              .last,
        );
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget, reason: tab);
      }
    });

    testWidgets('tablet: riel lateral', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await launch(tester);
      expect(find.byType(NavigationRail), findsOneWidget);
    });
  });
}
