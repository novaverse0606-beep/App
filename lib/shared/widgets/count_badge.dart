import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';

/// Contador lima (mensajes sin leer, notificaciones). Oculto si es 0.
class CountBadge extends StatelessWidget {
  const CountBadge({super.key, required this.count, this.muted = false});

  final int count;

  /// Chats silenciados: contador gris.
  final bool muted;

  static String format(int count) => count > 99 ? '99+' : '$count';

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    return Semantics(
      label: '$count sin leer',
      excludeSemantics: true,
      // Tamaño propio: no se estira aunque el padre ofrezca más espacio
      // (p. ej. como `trailing` de un ListTile).
      child: IntrinsicWidth(
        child: IntrinsicHeight(
          child: Container(
            constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: muted ? AppColors.greyMid : AppColors.lime,
              borderRadius: AppRadius.pill,
            ),
            child: Text(
              format(count),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                height: 1,
                color: muted ? AppColors.white : AppColors.onLime,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
