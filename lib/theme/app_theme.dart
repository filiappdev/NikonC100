import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_colors.dart';

class AppTheme {
  AppTheme._();

  static const String fontSans = 'PlusJakartaSans';
  static const String fontMono = 'JetBrainsMono';

  static TextTheme _buildTextTheme(Color onSurface, Color onSurfaceVariant) {
    return TextTheme(
      headlineSmall: TextStyle(
        fontFamily: fontSans,
        fontWeight: FontWeight.w800,
        fontSize: 22,
        height: 1.27,
        letterSpacing: -0.2,
        color: onSurface,
      ),
      titleLarge: TextStyle(
        fontFamily: fontSans,
        fontWeight: FontWeight.w700,
        fontSize: 18,
        height: 1.33,
        color: onSurface,
      ),
      titleMedium: TextStyle(
        fontFamily: fontSans,
        fontWeight: FontWeight.w700,
        fontSize: 15.5,
        height: 1.35,
        color: onSurface,
      ),
      titleSmall: TextStyle(
        fontFamily: fontSans,
        fontWeight: FontWeight.w800,
        fontSize: 14,
        height: 1.35,
        color: onSurface,
      ),
      bodyLarge: TextStyle(
        fontFamily: fontSans,
        fontWeight: FontWeight.w500,
        fontSize: 15,
        height: 1.44,
        color: onSurface,
      ),
      bodyMedium: TextStyle(
        fontFamily: fontSans,
        fontWeight: FontWeight.w500,
        fontSize: 14,
        height: 1.38,
        color: onSurface,
      ),
      bodySmall: TextStyle(
        fontFamily: fontSans,
        fontWeight: FontWeight.w500,
        fontSize: 12.5,
        height: 1.35,
        color: onSurfaceVariant,
      ),
      labelLarge: TextStyle(
        fontFamily: fontSans,
        fontWeight: FontWeight.w800,
        fontSize: 14,
        height: 1.35,
        color: onSurface,
      ),
      labelMedium: TextStyle(
        fontFamily: fontSans,
        fontWeight: FontWeight.w700,
        fontSize: 12.5,
        height: 1.3,
        color: onSurfaceVariant,
      ),
      labelSmall: TextStyle(
        fontFamily: fontSans,
        fontWeight: FontWeight.w700,
        fontSize: 11.5,
        height: 1.32,
        color: onSurfaceVariant,
      ),
    );
  }

  static InputDecorationTheme _inputTheme(ColorScheme scheme) {
    return InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      labelStyle: TextStyle(
        fontFamily: fontSans,
        fontWeight: FontWeight.w600,
        fontSize: 13.5,
        color: scheme.onSurfaceVariant,
      ),
      hintStyle: TextStyle(
        fontFamily: fontSans,
        fontWeight: FontWeight.w500,
        fontSize: 13,
        color: scheme.onSurfaceVariant.withValues(alpha: 0.85),
      ),
      floatingLabelStyle: TextStyle(
        fontFamily: fontSans,
        fontWeight: FontWeight.w700,
        color: scheme.primary,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      isDense: true,
    );
  }

  static NavigationBarThemeData _navBarTheme(ColorScheme scheme) {
    return NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 70,
      indicatorColor: scheme.primaryContainer,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontFamily: fontSans,
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
          color: selected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 22,
          color: selected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
        );
      }),
    );
  }

  static NavigationRailThemeData _navRailTheme(ColorScheme scheme) {
    return NavigationRailThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      indicatorColor: scheme.primaryContainer,
      selectedIconTheme: IconThemeData(color: scheme.onPrimaryContainer),
      unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
      selectedLabelTextStyle: TextStyle(
        fontFamily: fontSans,
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
      ),
      unselectedLabelTextStyle: TextStyle(
        fontFamily: fontSans,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: scheme.onSurfaceVariant,
      ),
    );
  }

  static ThemeData _buildTheme({
    required ColorScheme scheme,
    required Color scaffoldBg,
    required Color appBarColor,
  }) {
    final textTheme = _buildTextTheme(scheme.onSurface, scheme.onSurfaceVariant);

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffoldBg,
      fontFamily: fontSans,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: appBarColor,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 2,
        centerTitle: false,
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
        ),
      ),
      navigationBarTheme: _navBarTheme(scheme),
      navigationRailTheme: _navRailTheme(scheme),
      inputDecorationTheme: _inputTheme(scheme),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          textStyle: const TextStyle(
            fontFamily: fontSans,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          side: BorderSide(color: scheme.outlineVariant),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          textStyle: const TextStyle(
            fontFamily: fontSans,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: scheme.primaryContainer,
          selectedForegroundColor: scheme.onPrimaryContainer,
          side: BorderSide(color: scheme.outlineVariant),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.65)),
        ),
      ),
    );
  }

  static ThemeData light() {
    final base = ColorScheme.fromSeed(
      seedColor: AppColors.distoOrange,
      brightness: Brightness.light,
    );
    final scheme = base.copyWith(
      primary: AppColors.distoOrange,
      onPrimary: Colors.white,
      primaryContainer: AppColors.distoOrangeSoft,
      onPrimaryContainer: const Color(0xFF7C2D12),
      secondary: AppColors.resedaGreen,
      onSecondary: Colors.white,
      secondaryContainer: const Color(0xFFE3ECE2),
      onSecondaryContainer: const Color(0xFF1F311E),
      tertiary: AppColors.excelGreen,
      onTertiary: Colors.white,
      tertiaryContainer: const Color(0xFFD9F3E4),
      onTertiaryContainer: const Color(0xFF0A3820),
      error: AppColors.crosshairRed,
      onError: Colors.white,
      surface: AppColors.lightSurface,
      onSurface: AppColors.lightOnSurface,
      surfaceContainerLowest: AppColors.lightSurfaceContainerLowest,
      surfaceContainerLow: AppColors.lightSurfaceContainerLow,
      surfaceContainer: AppColors.lightSurfaceContainer,
      surfaceContainerHigh: AppColors.lightSurfaceContainerHigh,
      surfaceContainerHighest: AppColors.lightSurfaceContainerHighest,
      onSurfaceVariant: AppColors.lightOnSurfaceVariant,
      outline: AppColors.lightOutline,
      outlineVariant: AppColors.lightOutlineVariant,
    );

    return _buildTheme(
      scheme: scheme,
      scaffoldBg: AppColors.lightBackground,
      appBarColor: AppColors.nikonTopBar,
    );
  }

  static ThemeData dark() {
    final base = ColorScheme.fromSeed(
      seedColor: AppColors.distoOrange,
      brightness: Brightness.dark,
    );
    final scheme = base.copyWith(
      primary: AppColors.distoOrangeDark,
      onPrimary: const Color(0xFF2B1204),
      primaryContainer: const Color(0xFF7C2D12),
      onPrimaryContainer: AppColors.distoOrangeSoft,
      secondary: AppColors.resedaGreenDark,
      onSecondary: const Color(0xFF142414),
      secondaryContainer: const Color(0xFF2B3A29),
      onSecondaryContainer: const Color(0xFFD6E6D4),
      tertiary: const Color(0xFF4ADE80),
      onTertiary: const Color(0xFF052E16),
      tertiaryContainer: const Color(0xFF114226),
      onTertiaryContainer: const Color(0xFFBBF7D0),
      error: const Color(0xFFF87171),
      onError: const Color(0xFF450A0A),
      surface: AppColors.darkSurface,
      onSurface: AppColors.darkOnSurface,
      surfaceContainerLowest: AppColors.darkSurfaceContainerLowest,
      surfaceContainerLow: AppColors.darkSurfaceContainerLow,
      surfaceContainer: AppColors.darkSurfaceContainer,
      surfaceContainerHigh: AppColors.darkSurfaceContainerHigh,
      surfaceContainerHighest: AppColors.darkSurfaceContainerHighest,
      onSurfaceVariant: AppColors.darkOnSurfaceVariant,
      outline: AppColors.darkOutline,
      outlineVariant: AppColors.darkOutlineVariant,
    );

    return _buildTheme(
      scheme: scheme,
      scaffoldBg: AppColors.darkBackground,
      appBarColor: AppColors.nikonTopBarDark,
    );
  }
}
