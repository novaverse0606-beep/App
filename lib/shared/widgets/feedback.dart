import 'package:material_ui/material_ui.dart';

import '../../core/errors/app_failure.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';

extension AppFeedback on BuildContext {
  /// Mensaje breve en la parte inferior. Reemplaza al anterior.
  void showSnack(
    String message, {
    bool isError = false,
    SnackBarAction? action,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(this);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                isError
                    ? Icons.error_outline_rounded
                    : Icons.check_circle_outline_rounded,
                color: isError ? AppColors.danger : AppColors.lime,
                size: 20,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: Text(message)),
            ],
          ),
          action: action,
        ),
      );
  }

  void showFailure(AppFailure failure) =>
      showSnack(failure.message, isError: true);
}

/// Diálogo de confirmación. Devuelve `true` solo si el usuario confirma.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Cancelar',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actionsPadding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(foregroundColor: AppColors.greyLight),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(cancelLabel),
        ),
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: destructive ? AppColors.danger : AppColors.lime,
          ),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Opción de una hoja inferior de acciones.
class SheetAction<T> {
  const SheetAction({
    required this.value,
    required this.label,
    required this.icon,
    this.destructive = false,
  });

  final T value;
  final String label;
  final IconData icon;
  final bool destructive;
}

/// Hoja inferior con una lista de acciones; devuelve la elegida o `null`.
Future<T?> showActionSheet<T>(
  BuildContext context, {
  required List<SheetAction<T>> actions,
  String? title,
}) => showModalBottomSheet<T>(
  context: context,
  useSafeArea: true,
  builder: (context) => SafeArea(
    top: false,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
        for (final a in actions)
          ListTile(
            leading: Icon(
              a.icon,
              color: a.destructive ? AppColors.danger : AppColors.white,
            ),
            title: Text(
              a.label,
              style: a.destructive
                  ? const TextStyle(color: AppColors.danger)
                  : null,
            ),
            onTap: () => Navigator.of(context).pop(a.value),
          ),
        const SizedBox(height: AppSpacing.sm),
      ],
    ),
  ),
);
