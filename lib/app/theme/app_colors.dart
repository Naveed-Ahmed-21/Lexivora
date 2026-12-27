import 'package:flutter/material.dart';

/// Centralized color palette for Lexivora.
///
/// Exact brand tokens are defined in `docs/DESIGN_SYSTEM.md`.
abstract final class AppColors {
  /// Primary brand color: main actions and navigation emphasis.
  static const Color primary = Color(0xFF285C46);

  /// Darker shade of [primary] for pressed states.
  static const Color primaryPressed = Color(0xFF1E4635);

  /// Soft tint of [primary] for subtle selection backgrounds.
  static const Color primaryTint = Color(0xFFEAF1EC);

  /// App scaffold background (warm linen neutral).
  static const Color background = Color(0xFFF7F6F0);

  /// Elevated card and sheet surface.
  static const Color surface = Color(0xFFFFFFFF);

  /// Subtle recessed surface for inputs or neutral containers.
  static const Color surfaceMuted = Color(0xFFF0EFE8);

  /// Accent color for highlights and progress indicators.
  static const Color accent = Color(0xFFC7E6A5);

  /// Primary text color.
  static const Color textPrimary = Color(0xFF202820);

  /// Secondary / muted text color.
  static const Color textMuted = Color(0xFF7B827A);

  /// High-contrast secondary text for small labels and captions on [background].
  static const Color textSecondary = Color(0xFF4F574F);

  /// Hairline divider and outline border color.
  static const Color border = Color(0xFFE8E9E2);

  /// Slightly stronger border for focused or selected neutral elements.
  static const Color borderStrong = Color(0xFFCED2C7);

  /// Error and destructive state color.
  static const Color error = Color(0xFFCE4545);

  /// Subtle error surface tint.
  static const Color errorTint = Color(0xFFFBEDED);

  /// Disabled foreground/control color.
  static const Color disabled = Color(0xFFB5BAB2);
}
