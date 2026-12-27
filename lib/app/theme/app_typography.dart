import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Typography scale using the bundled offline Inter font family,
/// following `docs/DESIGN_SYSTEM.md`.
///
/// - Display: 32–38, bold
/// - Screen title: 24–28, bold
/// - Section title: 18–20, semibold
/// - Body: 14–16, regular
/// - Caption: 11–13, regular
///
/// Static Inter v4.1 weights (400, 500, 600, 700) are bundled under
/// `assets/fonts/` under the SIL Open Font License 1.1 (`assets/fonts/OFL.txt`).
abstract final class AppTypography {
  static const String fontFamily = 'Inter';

  static const TextStyle _base = TextStyle(fontFamily: fontFamily);

  static TextTheme buildTextTheme() {
    return TextTheme(
      displayLarge: _base.copyWith(
        fontSize: 36,
        fontWeight: FontWeight.w700,
        height: 1.15,
        letterSpacing: -0.6,
        color: AppColors.textPrimary,
      ),
      displayMedium: _base.copyWith(
        fontSize: 32,
        fontWeight: FontWeight.w700,
        height: 1.18,
        letterSpacing: -0.5,
        color: AppColors.textPrimary,
      ),
      headlineMedium: _base.copyWith(
        fontSize: 26,
        fontWeight: FontWeight.w700,
        height: 1.24,
        letterSpacing: -0.3,
        color: AppColors.textPrimary,
      ),
      headlineSmall: _base.copyWith(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        height: 1.25,
        letterSpacing: -0.2,
        color: AppColors.textPrimary,
      ),
      titleLarge: _base.copyWith(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 1.3,
        letterSpacing: -0.1,
        color: AppColors.textPrimary,
      ),
      titleMedium: _base.copyWith(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        height: 1.32,
        color: AppColors.textPrimary,
      ),
      titleSmall: _base.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        height: 1.35,
        color: AppColors.textPrimary,
      ),
      bodyLarge: _base.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 1.5,
        color: AppColors.textPrimary,
      ),
      bodyMedium: _base.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w400,
        height: 1.5,
        color: AppColors.textSecondary,
      ),
      bodySmall: _base.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: AppColors.textMuted,
      ),
      labelLarge: _base.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 1.2,
        letterSpacing: 0.1,
        color: AppColors.surface,
      ),
      labelMedium: _base.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        height: 1.3,
        color: AppColors.textSecondary,
      ),
      labelSmall: _base.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.3,
        color: AppColors.textMuted,
      ),
    );
  }
}
