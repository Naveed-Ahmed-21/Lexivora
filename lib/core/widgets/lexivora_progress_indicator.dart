import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_spacing.dart';

/// Clean horizontal progress indicator using Lexivora brand tokens.
class LexivoraProgressBar extends StatelessWidget {
  const LexivoraProgressBar({
    super.key,
    required this.value,
    this.height = 6,
    this.backgroundColor = AppColors.border,
    this.fillColor = AppColors.primary,
    this.semanticLabel = 'Progress',
  });

  /// Normalized completion value clamped between 0.0 and 1.0.
  final double value;
  final double height;
  final Color backgroundColor;
  final Color fillColor;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final clamped = value.clamp(0.0, 1.0);
    final percent = (clamped * 100).round();

    return Semantics(
      label: semanticLabel,
      value: '$percent%',
      child: ClipRRect(
        borderRadius: AppRadii.pillBorder,
        child: SizedBox(
          height: height,
          child: LinearProgressIndicator(
            value: clamped,
            backgroundColor: backgroundColor,
            valueColor: AlwaysStoppedAnimation<Color>(fillColor),
          ),
        ),
      ),
    );
  }
}
