import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/app/theme/app_colors.dart';
import 'package:lexivora/app/theme/app_spacing.dart';
import 'package:lexivora/app/theme/app_theme.dart';
import 'package:lexivora/app/theme/app_typography.dart';

double _contrastRatio(Color foreground, Color background) {
  final l1 = foreground.computeLuminance();
  final l2 = background.computeLuminance();
  final lighter = l1 > l2 ? l1 : l2;
  final darker = l1 > l2 ? l2 : l1;
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('Design system tokens', () {
    test('match documented brand hex values', () {
      expect(AppColors.primary, const Color(0xFF285C46));
      expect(AppColors.background, const Color(0xFFF7F6F0));
      expect(AppColors.surface, const Color(0xFFFFFFFF));
      expect(AppColors.accent, const Color(0xFFC7E6A5));
      expect(AppColors.textPrimary, const Color(0xFF202820));
      expect(AppColors.textMuted, const Color(0xFF7B827A));
      expect(AppColors.border, const Color(0xFFE8E9E2));
      expect(AppColors.error, const Color(0xFFCE4545));
    });

    test('meet WCAG AA contrast on primary interactive pairs', () {
      expect(
        _contrastRatio(AppColors.surface, AppColors.primary),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.textPrimary, AppColors.background),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.textPrimary, AppColors.accent),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.textSecondary, AppColors.background),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('keep spacing and button sizing within documented bounds', () {
      expect(AppSpacing.buttonHeight, inInclusiveRange(52, 58));
      expect(AppRadii.card, inInclusiveRange(16, 24));
      expect(AppSpacing.minTouchTarget, greaterThanOrEqualTo(48));
    });

    test('builds light theme with expected scaffold background and font', () {
      final theme = AppTheme.light();
      expect(theme.brightness, Brightness.light);
      expect(theme.scaffoldBackgroundColor, AppColors.background);
      expect(theme.colorScheme.primary, AppColors.primary);
      expect(theme.colorScheme.error, AppColors.error);
      expect(theme.textTheme.bodyLarge?.fontFamily, AppTypography.fontFamily);
    });
  });
}
