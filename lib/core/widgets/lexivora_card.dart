import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_spacing.dart';

/// Standard Lexivora surface card with hairline border and optional tap action.
///
/// Only renders ink feedback when [onTap] is provided so inert cards never
/// appear tappable.
class LexivoraCard extends StatelessWidget {
  const LexivoraCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.backgroundColor = AppColors.surface,
    this.borderColor = AppColors.border,
    this.onTap,
    this.semanticLabel,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color backgroundColor;
  final Color borderColor;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: AppRadii.cardBorder,
      side: BorderSide(color: borderColor),
    );

    final content = Padding(padding: padding, child: child);

    final card = Material(
      color: backgroundColor,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? content
          : InkWell(onTap: onTap, customBorder: shape, child: content),
    );

    if (semanticLabel == null) {
      return card;
    }

    return Semantics(label: semanticLabel, button: onTap != null, child: card);
  }
}
