import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_spacing.dart';

/// Primary solid action button matching the Lexivora design system.
class LexivoraPrimaryButton extends StatelessWidget {
  const LexivoraPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.icon,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final effectiveOnPressed = isLoading ? null : onPressed;
    final button = ElevatedButton(
      onPressed: effectiveOnPressed,
      style: expand
          ? null
          : ElevatedButton.styleFrom(
              minimumSize: const Size(0, AppSpacing.buttonHeight),
            ),
      child: _ButtonContent(
        label: label,
        isLoading: isLoading,
        icon: icon,
        spinnerColor: AppColors.textMuted,
      ),
    );

    return Semantics(
      button: true,
      enabled: effectiveOnPressed != null,
      label: isLoading ? '$label, loading' : label,
      child: expand ? SizedBox(width: double.infinity, child: button) : button,
    );
  }
}

/// Secondary outlined button for supporting actions.
class LexivoraSecondaryButton extends StatelessWidget {
  const LexivoraSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.icon,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final effectiveOnPressed = isLoading ? null : onPressed;
    final button = OutlinedButton(
      onPressed: effectiveOnPressed,
      style: expand
          ? null
          : OutlinedButton.styleFrom(
              minimumSize: const Size(0, AppSpacing.buttonHeight),
            ),
      child: _ButtonContent(
        label: label,
        isLoading: isLoading,
        icon: icon,
        spinnerColor: AppColors.primary,
      ),
    );

    return Semantics(
      button: true,
      enabled: effectiveOnPressed != null,
      label: isLoading ? '$label, loading' : label,
      child: expand ? SizedBox(width: double.infinity, child: button) : button,
    );
  }
}

class _ButtonContent extends StatelessWidget {
  const _ButtonContent({
    required this.label,
    required this.isLoading,
    required this.icon,
    required this.spinnerColor,
  });

  final String label;
  final bool isLoading;
  final IconData? icon;
  final Color spinnerColor;

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          valueColor: AlwaysStoppedAnimation<Color>(spinnerColor),
        ),
      );
    }

    if (icon == null) {
      return Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 18),
        const SizedBox(width: AppSpacing.sm),
        Flexible(
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ],
    );
  }
}
