import 'package:material_ui/material_ui.dart';

/// Paleta oficial de la identidad visual. No modificar sin decisión de diseño.
abstract final class AppColors {
  static const black = Color(0xFF080808);
  static const blackSecondary = Color(0xFF111111);
  static const greyDark = Color(0xFF1C1C1C);
  static const greyMid = Color(0xFF303030);
  static const greyLight = Color(0xFFA0A0A0);
  static const white = Color(0xFFF5F5F5);
  static const lime = Color(0xFFB7FF00);

  // --- Derivados (no son colores nuevos: variaciones de la paleta) ---

  /// Texto/iconos sobre lima.
  static const onLime = black;

  /// Lima translúcido para fondos seleccionados y halos.
  static const limeSoft = Color(0x29B7FF00); // 16 %
  static const limeGlow = Color(0x66B7FF00); // 40 %

  /// Texto atenuado (desactivado, marcas de hora).
  static const greyFaint = Color(0xFF6A6A6A);

  // --- Funcional ---

  /// Único color fuera de la paleta: errores y acciones destructivas.
  /// Rojo apagado para no competir con el lima.
  static const danger = Color(0xFFFF5C5C);
}
