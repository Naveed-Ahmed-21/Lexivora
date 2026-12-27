import 'package:flutter/material.dart';

import '../../app/theme/app_spacing.dart';

/// Constrains page content width and applies consistent safe-area padding
/// across small phones, large phones, and wide windows.
class ResponsivePage extends StatelessWidget {
  const ResponsivePage({
    super.key,
    required this.child,
    this.maxWidth = AppSpacing.maxContentWidth,
    this.padding,
    this.safeTop = true,
    this.safeBottom = true,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;
  final bool safeTop;
  final bool safeBottom;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: safeTop,
      bottom: safeBottom,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= AppSpacing.wideBreakpoint;
          final horizontal = isWide
              ? AppSpacing.pageHorizontalWide
              : AppSpacing.pageHorizontal;

          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: Padding(
                padding:
                    padding ??
                    EdgeInsets.symmetric(
                      horizontal: horizontal,
                      vertical: AppSpacing.md,
                    ),
                child: child,
              ),
            ),
          );
        },
      ),
    );
  }
}
