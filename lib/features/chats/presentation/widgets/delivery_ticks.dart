import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/delivery_status.dart';

/// Reloj (pendiente), check (enviado), doble check gris (entregado) o
/// doble check lima (leído).
class DeliveryTicks extends StatelessWidget {
  const DeliveryTicks({super.key, required this.status, this.size = 16});

  final DeliveryStatus status;
  final double size;

  static String label(DeliveryStatus s) => switch (s) {
    DeliveryStatus.pending => 'Enviando',
    DeliveryStatus.sent => 'Enviado',
    DeliveryStatus.delivered => 'Entregado',
    DeliveryStatus.read => 'Leído',
  };

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (status) {
      DeliveryStatus.pending => (Icons.schedule_rounded, AppColors.greyFaint),
      DeliveryStatus.sent => (Icons.done_rounded, AppColors.greyLight),
      DeliveryStatus.delivered => (Icons.done_all_rounded, AppColors.greyLight),
      DeliveryStatus.read => (Icons.done_all_rounded, AppColors.lime),
    };
    return Semantics(
      label: label(status),
      child: Icon(
        icon,
        size: status == DeliveryStatus.pending ? size - 3 : size,
        color: color,
      ),
    );
  }
}
