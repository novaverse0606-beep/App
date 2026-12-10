import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Espaciado en múltiplos de 4.
abstract final class AppSpacing {
  static const xxs = 2.0;
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const xxxl = 48.0;

  /// Margen horizontal estándar de pantalla.
  static const screen = EdgeInsets.symmetric(horizontal: lg);
}

abstract final class AppRadius {
  static const sm = 10.0;
  static const md = 14.0;
  static const lg = 20.0;
  static const xl = 28.0;

  static const smAll = BorderRadius.all(Radius.circular(sm));
  static const mdAll = BorderRadius.all(Radius.circular(md));
  static const lgAll = BorderRadius.all(Radius.circular(lg));
  static const xlAll = BorderRadius.all(Radius.circular(xl));
  static const pill = BorderRadius.all(Radius.circular(999));
}

abstract final class AppDurations {
  static const fast = Duration(milliseconds: 150);
  static const normal = Duration(milliseconds: 250);
  static const slow = Duration(milliseconds: 400);

  /// Respeta "Quitar animaciones" de accesibilidad.
  static Duration of(BuildContext context, Duration d) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false ? Duration.zero : d;
}

abstract final class AppCurves {
  static const standard = Curves.easeOutCubic;
  static const emphasized = Curves.easeOutQuart;
}

/// Efectos de iluminación verde lima (sutiles: un único BoxShadow).
abstract final class AppGlow {
  static List<BoxShadow> lime({double intensity = 1}) => [
    BoxShadow(
      color: AppColors.lime.withValues(alpha: 0.28 * intensity),
      blurRadius: 18 * intensity,
      spreadRadius: -2,
    ),
  ];

  static const none = <BoxShadow>[];
}

/// Ancho máximo del contenido en tablets/pantallas grandes.
abstract final class AppBreakpoints {
  static const contentMaxWidth = 640.0;

  /// A partir de aquí se usa riel de navegación lateral.
  static const expanded = 840.0;
}
