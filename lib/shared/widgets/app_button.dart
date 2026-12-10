import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';
import 'pressable_scale.dart';

enum AppButtonVariant { primary, secondary, ghost, danger }

/// Botón estándar. Con [onPressed] nulo o [isLoading] queda deshabilitado,
/// así nunca hay botones que "parecen" funcionar y no lo hacen.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.icon,
    this.isLoading = false,
    this.expand = true,
  });

  const AppButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.expand = true,
  }) : variant = AppButtonVariant.secondary;

  const AppButton.ghost({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.expand = false,
  }) : variant = AppButtonVariant.ghost;

  const AppButton.danger({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.expand = true,
  }) : variant = AppButtonVariant.danger;

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final IconData? icon;
  final bool isLoading;
  final bool expand;

  bool get _enabled => onPressed != null && !isLoading;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (variant) {
      AppButtonVariant.primary => (AppColors.lime, AppColors.onLime),
      AppButtonVariant.secondary => (AppColors.greyDark, AppColors.white),
      AppButtonVariant.ghost => (Colors.transparent, AppColors.lime),
      AppButtonVariant.danger => (AppColors.greyDark, AppColors.danger),
    };
    final disabled = !_enabled && !isLoading;

    final content = AnimatedSwitcher(
      duration: AppDurations.of(context, AppDurations.fast),
      child: isLoading
          ? SizedBox.square(
              key: const ValueKey('loading'),
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2.4, color: fg),
            )
          : Row(
              key: const ValueKey('label'),
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 20),
                  const SizedBox(width: AppSpacing.sm),
                ],
                Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
              ],
            ),
    );

    final button = Semantics(
      container: true,
      button: true,
      enabled: _enabled,
      label: isLoading ? '$label, cargando' : null,
      child: AnimatedContainer(
        duration: AppDurations.of(context, AppDurations.normal),
        decoration: BoxDecoration(
          color: disabled
              ? (variant == AppButtonVariant.ghost
                    ? Colors.transparent
                    : AppColors.greyMid)
              : bg,
          borderRadius: AppRadius.mdAll,
          boxShadow: variant == AppButtonVariant.primary && _enabled
              ? AppGlow.lime(intensity: 0.7)
              : AppGlow.none,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: _enabled ? onPressed : null,
            borderRadius: AppRadius.mdAll,
            splashColor: fg.withValues(alpha: 0.12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52, minWidth: 64),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                child: Center(
                  widthFactor: 1,
                  child: DefaultTextStyle.merge(
                    style: Theme.of(context).textTheme.labelLarge!
                        .copyWith(color: disabled ? AppColors.greyLight : fg),
                    child: IconTheme.merge(
                      data: IconThemeData(
                        color: disabled ? AppColors.greyLight : fg,
                      ),
                      child: ExcludeSemantics(
                        excluding: isLoading,
                        child: content,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return PressableScale(
      enabled: _enabled,
      child: expand ? SizedBox(width: double.infinity, child: button) : button,
    );
  }
}
