import 'package:flutter/material.dart';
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
        fontSize: 20,
        height: 1.3,
        color: onSurface,
      ),
      titleMedium: TextStyle(
        fontFamily: fontSans,
        fontWeight: FontWeight.w700,
        fontSize: 16,
        height: 1.375,
        color: onSurface,
      ),
      titleSmall: TextStyle(
        fontFamily: fontSans,
        fontWeight: FontWeight.w700,
        fontSize: 13,
        height: 1.38,
        color: onSurface,
      ),
      bodyLarge: TextStyle(
        fontFamily: fontSans,
        fontWeight: FontWeight.w400,
        fontSize: 15,
        height: 1.46,
        color: onSurface,
      ),
      bodyMedium: TextStyle(
        fontFamily: fontSans,
        fontWeight: FontWeight.w400,
        fontSize: 13,
        height: 1.38,
        color: onSurface,
      ),
      labelLarge: TextStyle(
        fontFamily: fontSans,
        fontWeight: FontWeight.w700,
        fontSize: 13,
        height: 1.38,
        color: onSurfaceVariant,
      ),
      labelMedium: TextStyle(
        fontFamily: fontSans,
        fontWeight: FontWeight.w600,
        fontSize: 11,
        height: 1.27,
        color: onSurfaceVariant,
      ),
      labelSmall: TextStyle(
        fontFamily: fontSans,
        fontWeight: FontWeight.w600,
        fontSize: 10,
        height: 1.4,
        color: onSurfaceVariant,
      ),
    );
  }

  static ThemeData light() {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: AppColors.distoOrange,
      onPrimary: Colors.white,
      primaryContainer: AppColors.distoOrangeSoft,
      onPrimaryContainer: Color(0xFF7C2D12),
      secondary: AppColors.resedaGreen,
      onSecondary: Colors.white,
      secondaryContainer: Color(0xFFE3ECE2),
      onSecondaryContainer: Color(0xFF213320),
      tertiary: AppColors.excelGreen,
      onTertiary: Colors.white,
      error: AppColors.crosshairRed,
      onError: Colors.white,
      surface: AppColors.lightSurface,
      onSurface: AppColors.lightOnSurface,
      surfaceContainerLow: AppColors.lightSurfaceSub,
      surfaceContainerHighest: AppColors.lightSurfaceVariant,
      onSurfaceVariant: AppColors.lightOnSurfaceVariant,
      outline: AppColors.lightOutline,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.lightBackground,
      fontFamily: fontSans,
      textTheme: _buildTextTheme(
        AppColors.lightOnSurface,
        AppColors.lightOnSurfaceVariant,
      ),
      cardTheme: CardThemeData(
        color: AppColors.lightSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: AppColors.lightOutline.withValues(alpha: 0.45)),
        ),
      ),
    );
  }

  static ThemeData dark() {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: AppColors.distoOrangeDark,
      onPrimary: Color(0xFF2B1204),
      primaryContainer: Color(0xFF7C2D12),
      onPrimaryContainer: AppColors.distoOrangeSoft,
      secondary: AppColors.resedaGreenDark,
      onSecondary: Color(0xFF142414),
      secondaryContainer: Color(0xFF2C3B2A),
      onSecondaryContainer: Color(0xFFD6E6D4),
      tertiary: Color(0xFF4ADE80),
      onTertiary: Color(0xFF052E16),
      error: Color(0xFFF87171),
      onError: Color(0xFF450A0A),
      surface: AppColors.darkSurface,
      onSurface: AppColors.darkOnSurface,
      surfaceContainerLow: AppColors.darkSurfaceSub,
      surfaceContainerHighest: AppColors.darkSurfaceVariant,
      onSurfaceVariant: AppColors.darkOnSurfaceVariant,
      outline: AppColors.darkOutline,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.darkBackground,
      fontFamily: fontSans,
      textTheme: _buildTextTheme(
        AppColors.darkOnSurface,
        AppColors.darkOnSurfaceVariant,
      ),
      cardTheme: CardThemeData(
        color: AppColors.darkSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: AppColors.darkOutline.withValues(alpha: 0.6)),
        ),
      ),
    );
  }
}
