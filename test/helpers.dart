import 'package:material_ui/material_ui.dart';
import 'package:zync/core/theme/app_theme.dart';

/// Envuelve un widget con el tema de la app para probarlo aislado.
Widget themed(Widget child) => MaterialApp(
  theme: AppTheme.dark,
  home: Scaffold(body: Center(child: child)),
);
