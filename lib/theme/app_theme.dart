import 'package:flutter/material.dart';

/// Centralized design tokens matching the Contacts Manager UI.
class AppColors {
  AppColors._();

  static const Color background = Color(0xFFF3F5F9);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFE9ECF1);
  static const Color border = Color(0xFFE5E7EB);
  static const Color divider = Color(0xFFF1F5F9);

  static const Color primary = Color(0xFF0058C7);
  static const Color primaryBright = Color(0xFF0066FF);
  static const Color primaryLink = Color(0xFF0062CC);

  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color textMuted = Color(0xFF94A3B8);

  // Status: Success / Online / Synced
  static const Color successBg = Color(0xFFDCFCE7);
  static const Color successText = Color(0xFF15803D);
  static const Color successDot = Color(0xFF16A34A);

  // Status: Warning / Offline / Pending
  static const Color warningBg = Color(0xFFFEF3C7);
  static const Color warningBannerBg = Color(0xFFFEF5E4);
  static const Color warningText = Color(0xFF92400E);
  static const Color warningAccent = Color(0xFFB45309);

  // Status: Info / Syncing
  static const Color infoBg = Color(0xFFE0E7FF);
  static const Color infoText = Color(0xFF1D4ED8);

  // Status: Error / Failed / Delete
  static const Color errorBg = Color(0xFFFEE2E2);
  static const Color errorText = Color(0xFFDC2626);
}

class AppTheme {
  AppTheme._();

  static ThemeData get light {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        surface: AppColors.surface,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: AppColors.primaryLink),
        titleTextStyle: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.divider,
        thickness: 1,
        space: 1,
      ),
    );
  }

  static ThemeData get dark => ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: Brightness.dark,
    ),
  );
}
