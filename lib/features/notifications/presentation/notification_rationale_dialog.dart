import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';

/// Shared rationale dialog explaining why Articulation requests notification
/// permission before invoking the OS prompt.
///
/// Returns `true` when the learner taps **Allow reminders**, or `false` when
/// dismissed or declined.
Future<bool> showNotificationRationaleDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text('Stay consistent with gentle reminders'),
      content: const Text(
        'Articulation uses local reminders on your device to nudge you about '
        'your daily 10 words, due reviews, and streaks. No spam, no reminders '
        'for goals you already finished, and you can adjust quiet hours anytime.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Not now'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.surface,
          ),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Allow reminders'),
        ),
      ],
    ),
  );
  return result == true;
}

/// Shows a non-blocking Snackbar explaining how to enable notifications in
/// system settings when permission is denied or blocked.
void showNotificationBlockedSnackBar(
  BuildContext context, {
  required VoidCallback onOpenSettings,
}) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: const Text(
          'Notifications are blocked in system settings. Enable them to receive learning reminders.',
        ),
        action: SnackBarAction(
          label: 'Settings',
          textColor: AppColors.accent,
          onPressed: onOpenSettings,
        ),
      ),
    );
}
