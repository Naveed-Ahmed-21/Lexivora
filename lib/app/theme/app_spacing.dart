import 'package:flutter/material.dart';

/// Spacing, sizing, and corner radius tokens aligned to an 8-point rhythm.
abstract final class AppSpacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;

  /// Standard horizontal page padding on mobile screens.
  static const double pageHorizontal = 20;

  /// Horizontal page padding on wider screens.
  static const double pageHorizontalWide = 24;

  /// Maximum readable content width on tablets and desktop windows.
  static const double maxContentWidth = 560;

  /// Breakpoint where wider horizontal padding is applied.
  static const double wideBreakpoint = 600;

  /// Standard primary/secondary button height (52–58 range in design system).
  static const double buttonHeight = 54;

  /// Minimum interactive touch target size for accessibility.
  static const double minTouchTarget = 48;
}

/// Corner radius tokens for consistent geometry across the app.
abstract final class AppRadii {
  static const double control = 12;
  static const double card = 20;
  static const double sheet = 24;
  static const double pill = 999;

  static const BorderRadius controlBorder = BorderRadius.all(
    Radius.circular(control),
  );
  static const BorderRadius cardBorder = BorderRadius.all(
    Radius.circular(card),
  );
  static const BorderRadius sheetBorder = BorderRadius.all(
    Radius.circular(sheet),
  );
  static const BorderRadius pillBorder = BorderRadius.all(
    Radius.circular(pill),
  );
}

/// Motion durations and easing curve shared across transitions.
abstract final class AppMotion {
  static const Duration fast = Duration(milliseconds: 160);
  static const Duration normal = Duration(milliseconds: 280);
  static const Duration splashDelay = Duration(milliseconds: 1400);
  static const Curve curve = Curves.easeOutCubic;
}
