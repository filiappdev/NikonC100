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

  static InputDecorationTheme _inputTheme(ColorScheme scheme, Color outline) {
    return InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: outline.withValues(alpha: 0.45)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: outline.withValues(alpha: 0.45)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.primary, width: 1.8),
      ),
      isDense: true,
    );
  }

  static NavigationBarThemeData _navBarTheme(ColorScheme scheme) {
    return NavigationBarThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: scheme.surface,
      elevation: 3,
      height: 68,
      indicatorColor: scheme.primaryContainer,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontFamily: fontSans,
          fontSize: 11.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
          color: selected ? scheme.primary : scheme.onSurfaceVariant,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 22,
          color: selected ? scheme.primary : scheme.onSurfaceVariant,
        );
      }),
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
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.nikonTopBar,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 2,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
        ),
      ),
      navigationBarTheme: _navBarTheme(scheme),
      inputDecorationTheme: _inputTheme(scheme, AppColors.lightOutline),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: AppColors.lightSurface,
        surfaceTintColor: AppColors.lightSurface,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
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
        color: AppColors.lightSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: AppColors.lightOutline.withValues(alpha: 0.35)),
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
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF4D5248),
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 2,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
        ),
      ),
      navigationBarTheme: _navBarTheme(scheme),
      inputDecorationTheme: _inputTheme(scheme, AppColors.darkOutline),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.darkSurface,
        surfaceTintColor: AppColors.darkSurface,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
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
        color: AppColors.darkSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: AppColors.darkOutline.withValues(alpha: 0.5)),
        ),
      ),
    );
  }
}
