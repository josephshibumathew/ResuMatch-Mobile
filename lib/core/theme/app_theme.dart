import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Design tokens mirrored from the web app's Tailwind config
/// (`frontend/tailwind.config.js`) so the mobile app matches its palette.
class AppColors {
  AppColors._();

  // `primary` scale (Tailwind blue)
  static const primary50 = Color(0xFFEFF6FF);
  static const primary100 = Color(0xFFDBEAFE);
  static const primary200 = Color(0xFFBFDBFE);
  static const primary300 = Color(0xFF93C5FD);
  static const primary400 = Color(0xFF60A5FA);
  static const primary500 = Color(0xFF3B82F6);
  static const primary600 = Color(0xFF2563EB);
  static const primary700 = Color(0xFF1D4ED8);
  static const primary800 = Color(0xFF1E40AF);
  static const primary900 = Color(0xFF1E3A8A);

  // `secondary` scale (Tailwind slate)
  static const secondary50 = Color(0xFFF8FAFC);
  static const secondary100 = Color(0xFFF1F5F9);
  static const secondary200 = Color(0xFFE2E8F0);
  static const secondary300 = Color(0xFFCBD5E1);
  static const secondary400 = Color(0xFF94A3B8);
  static const secondary500 = Color(0xFF64748B);
  static const secondary600 = Color(0xFF475569);
  static const secondary700 = Color(0xFF334155);
  static const secondary800 = Color(0xFF1E293B);
  static const secondary900 = Color(0xFF0F172A);

  static const success = Color(0xFF16A34A);
  static const warning = Color(0xFFD97706);
  static const error = Color(0xFFDC2626);
}

/// Spacing scale used across the app; prefer these over raw numbers so
/// spacing stays consistent as features are built out.
class AppSpacing {
  AppSpacing._();

  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const xxl = 48.0;
}

class AppTheme {
  AppTheme._();

  static ThemeData get light => _themeFrom(Brightness.light);
  static ThemeData get dark => _themeFrom(Brightness.dark);

  static ThemeData _themeFrom(Brightness brightness) {
    final isDark = brightness == Brightness.dark;

    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary600,
      brightness: brightness,
      primary: AppColors.primary600,
      secondary: AppColors.secondary600,
      error: AppColors.error,
      surface: isDark ? AppColors.secondary900 : Colors.white,
    );

    final textTheme = GoogleFonts.interTextTheme(
      isDark ? ThemeData.dark().textTheme : ThemeData.light().textTheme,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      textTheme: textTheme,
      scaffoldBackgroundColor:
          isDark ? AppColors.secondary900 : AppColors.secondary50,
      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? AppColors.secondary900 : Colors.white,
        foregroundColor:
            isDark ? AppColors.secondary50 : AppColors.secondary900,
        elevation: 0,
        centerTitle: false,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary600,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? AppColors.secondary800 : Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(
            color: isDark ? AppColors.secondary700 : AppColors.secondary200,
          ),
        ),
      ),
      cardTheme: CardThemeData(
        color: isDark ? AppColors.secondary800 : Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: isDark ? AppColors.secondary700 : AppColors.secondary200,
          ),
        ),
      ),
    );
  }
}
