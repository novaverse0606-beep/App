import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_tokens.dart';
import 'app_typography.dart';

/// Tema único (siempre oscuro) de la aplicación.
abstract final class AppTheme {
  static const systemOverlay = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: AppColors.black,
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarDividerColor: AppColors.black,
  );

  static const colorScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: AppColors.lime,
    onPrimary: AppColors.onLime,
    primaryContainer: AppColors.limeSoft,
    onPrimaryContainer: AppColors.lime,
    secondary: AppColors.lime,
    onSecondary: AppColors.onLime,
    surface: AppColors.blackSecondary,
    onSurface: AppColors.white,
    onSurfaceVariant: AppColors.greyLight,
    surfaceContainerLowest: AppColors.black,
    surfaceContainerLow: AppColors.blackSecondary,
    surfaceContainer: AppColors.blackSecondary,
    surfaceContainerHigh: AppColors.greyDark,
    surfaceContainerHighest: AppColors.greyDark,
    outline: AppColors.greyMid,
    outlineVariant: AppColors.greyDark,
    error: AppColors.danger,
    onError: AppColors.black,
    inverseSurface: AppColors.white,
    onInverseSurface: AppColors.black,
    shadow: Colors.black,
    scrim: Colors.black,
  );

  static ThemeData get dark {
    final base = AppTypography.textTheme.apply(
      fontFamily: AppTypography.fontFamily,
      bodyColor: AppColors.white,
      displayColor: AppColors.white,
    );
    // `apply` pinta todo de blanco: el texto pequeño vuelve a ser secundario.
    final text = base.copyWith(
      bodySmall: base.bodySmall!.copyWith(color: AppColors.greyLight),
    );
    const inputBorder = OutlineInputBorder(
      borderRadius: AppRadius.mdAll,
      borderSide: BorderSide(color: AppColors.greyDark),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      fontFamily: AppTypography.fontFamily,
      textTheme: text,
      scaffoldBackgroundColor: AppColors.black,
      canvasColor: AppColors.black,
      splashFactory: InkRipple.splashFactory,
      highlightColor: Colors.transparent,
      splashColor: AppColors.limeSoft,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(
            backgroundColor: AppColors.black,
          ),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.black,
        surfaceTintColor: Colors.transparent,
        foregroundColor: AppColors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: systemOverlay,
        titleTextStyle: text.headlineSmall,
        titleSpacing: AppSpacing.lg,
      ),
      iconTheme: const IconThemeData(color: AppColors.white, size: 24),
      dividerTheme: const DividerThemeData(
        color: AppColors.greyDark,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.greyDark,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.lg,
        ),
        hintStyle: text.bodyLarge!.copyWith(color: AppColors.greyFaint),
        labelStyle: text.bodyLarge!.copyWith(color: AppColors.greyLight),
        // Lima solo con foco; en reposo, gris; con error, rojo.
        floatingLabelStyle: WidgetStateTextStyle.resolveWith(
          (states) => text.bodyMedium!.copyWith(
            color: states.contains(WidgetState.error)
                ? AppColors.danger
                : states.contains(WidgetState.focused)
                ? AppColors.lime
                : AppColors.greyLight,
          ),
        ),
        helperStyle: text.bodySmall,
        helperMaxLines: 2,
        errorStyle: text.bodySmall!.copyWith(color: AppColors.danger),
        prefixIconColor: AppColors.greyLight,
        suffixIconColor: AppColors.greyLight,
        counterStyle: text.labelSmall!.copyWith(color: AppColors.greyFaint),
        border: inputBorder,
        enabledBorder: inputBorder,
        disabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: AppColors.lime, width: 1.5),
        ),
        errorBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: AppColors.danger),
        ),
        focusedErrorBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: AppColors.danger, width: 1.5),
        ),
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: AppColors.lime,
        selectionColor: AppColors.limeGlow,
        selectionHandleColor: AppColors.lime,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.lime,
          foregroundColor: AppColors.onLime,
          disabledBackgroundColor: AppColors.greyMid,
          disabledForegroundColor: AppColors.greyLight,
          minimumSize: const Size(64, 52),
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
          textStyle: text.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.white,
          side: const BorderSide(color: AppColors.greyMid),
          minimumSize: const Size(64, 52),
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.lime,
          textStyle: text.labelLarge,
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.smAll),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: AppColors.white,
          highlightColor: AppColors.limeSoft,
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.lime,
        foregroundColor: AppColors.onLime,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.lgAll),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: AppColors.greyLight,
        titleTextStyle: text.titleMedium,
        subtitleTextStyle: text.bodyMedium!.copyWith(
          color: AppColors.greyLight,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        minVerticalPadding: AppSpacing.md,
        selectedColor: AppColors.lime,
        selectedTileColor: AppColors.limeSoft,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.onLime
              : AppColors.greyLight,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.lime
              : AppColors.greyMid,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.lime
              : Colors.transparent,
        ),
        checkColor: const WidgetStatePropertyAll(AppColors.onLime),
        side: const BorderSide(color: AppColors.greyLight, width: 1.5),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.smAll),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.lime
              : AppColors.greyLight,
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.lime,
        linearTrackColor: AppColors.greyMid,
        circularTrackColor: Colors.transparent,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.greyDark,
        selectedColor: AppColors.lime,
        disabledColor: AppColors.greyDark,
        labelStyle: text.labelMedium!,
        secondaryLabelStyle: text.labelMedium!.copyWith(
          color: AppColors.onLime,
        ),
        checkmarkColor: AppColors.onLime,
        side: BorderSide.none,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.pill),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.greyDark,
        contentTextStyle: text.bodyMedium,
        actionTextColor: AppColors.lime,
        elevation: 0,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.blackSecondary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadius.xlAll,
          side: BorderSide(color: AppColors.greyDark),
        ),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium!.copyWith(color: AppColors.greyLight),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.blackSecondary,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: Color(0xB3000000),
        elevation: 0,
        showDragHandle: true,
        dragHandleColor: AppColors.greyMid,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.xl),
          ),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.greyDark,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        textStyle: text.bodyLarge,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: const BoxDecoration(
          color: AppColors.greyMid,
          borderRadius: AppRadius.smAll,
        ),
        textStyle: text.labelMedium,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: AppColors.black,
        indicatorColor: AppColors.limeSoft,
        selectedIconTheme: const IconThemeData(color: AppColors.lime),
        unselectedIconTheme: const IconThemeData(color: AppColors.greyLight),
        selectedLabelTextStyle: text.labelSmall!.copyWith(
          color: AppColors.lime,
        ),
        unselectedLabelTextStyle: text.labelSmall!.copyWith(
          color: AppColors.greyLight,
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: AppColors.lime,
        unselectedLabelColor: AppColors.greyLight,
        indicatorColor: AppColors.lime,
        dividerColor: AppColors.greyDark,
        labelStyle: text.labelLarge,
        unselectedLabelStyle: text.labelLarge,
      ),
    );
  }
}
