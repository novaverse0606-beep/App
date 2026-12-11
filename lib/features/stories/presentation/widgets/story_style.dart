import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';

/// Fondos de las historias de texto: la paleta de la app.
abstract final class StoryBackgrounds {
  static const colors = <Color>[
    AppColors.lime,
    AppColors.greyDark,
    AppColors.greyMid,
    AppColors.blackSecondary,
    AppColors.white,
  ];

  static Color resolve(int? argb) =>
      argb == null ? AppColors.greyDark : Color(argb);

  /// Texto legible sobre [background].
  static Color foreground(Color background) =>
      background.computeLuminance() > 0.5 ? AppColors.black : AppColors.white;

  static int argb(Color c) => c.toARGB32();
}

/// Estilo del texto de una historia: más pequeño cuanto más largo.
TextStyle storyTextStyle(BuildContext context, String text, Color color) {
  final base = Theme.of(context).textTheme.headlineMedium!;
  final size = switch (text.length) {
    < 40 => 34.0,
    < 120 => 26.0,
    < 300 => 20.0,
    _ => 16.0,
  };
  return base.copyWith(
    color: color,
    fontSize: size,
    height: 1.25,
    fontWeight: FontWeight.w600,
  );
}
