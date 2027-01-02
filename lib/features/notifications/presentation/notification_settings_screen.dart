import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/section_header.dart';
import '../application/notification_providers.dart';
import '../domain/notification_models.dart';
import 'notification_rationale_dialog.dart';

/// User-configurable local notification preferences following the Articulation
/// design system.
///
/// Never requests OS permission on app launch; explains the benefit before
/// prompting when the learner opts in.
class NotificationSettingsScreen extends ConsumerStatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  ConsumerState<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends ConsumerState<NotificationSettingsScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(notificationControllerProvider.notifier)
          .refreshPermissionAndReconcile();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref
          .read(notificationControllerProvider.notifier)
          .refreshPermissionAndReconcile();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _showPermissionBlockedSnackBar() {
    final controller = ref.read(notificationControllerProvider.notifier);
    showNotificationBlockedSnackBar(
      context,
      onOpenSettings: () {
        controller.openSystemSettings();
      },
    );
  }

  Future<void> _toggleMaster(bool enable) async {
    final controller = ref.read(notificationControllerProvider.notifier);
    if (!enable) {
      await controller.setMasterEnabled(false);
      return;
    }

    final current = ref.read(notificationControllerProvider);
    if (current.permissionState ==
        NotificationPermissionState.permanentlyDenied) {
      _showPermissionBlockedSnackBar();
      return;
    }

    if (!current.permissionState.isGranted &&
        current.permissionState != NotificationPermissionState.unavailable &&
        !current.preferences.hasAskedPermission) {
      final proceed = await showNotificationRationaleDialog(context);
      if (!proceed || !mounted) return;
    }

    final result = await controller.setMasterEnabled(true);
    if (!mounted) return;

    if (result.isDeniedOrBlocked) {
      _showPermissionBlockedSnackBar();
    } else if (result == NotificationPermissionState.unavailable) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Notifications are not available on this device.'),
          ),
        );
    }
  }

  Future<void> _pickTime({
    required NotificationTimeOfDay initial,
    required ValueChanged<NotificationTimeOfDay> onSelected,
  }) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial.hour, minute: initial.minute),
    );
    if (picked == null || !mounted) return;
    onSelected(NotificationTimeOfDay(hour: picked.hour, minute: picked.minute));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notificationControllerProvider);
    final controller = ref.read(notificationControllerProvider.notifier);
    final prefs = state.preferences;
    final controlsEnabled =
        prefs.masterEnabled && state.permissionState.isGranted;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Notifications')),
      body: ResponsivePage(
        padding: EdgeInsets.zero,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageHorizontal,
            AppSpacing.sm,
            AppSpacing.pageHorizontal,
            AppSpacing.xl,
          ),
          children: [
            LexivoraCard(
              padding: EdgeInsets.zero,
              child: SwitchListTile(
                value: prefs.masterEnabled,
                onChanged: state.isBusy ? null : _toggleMaster,
                title: Text('Enable reminders', style: textTheme.titleSmall),
                subtitle: Text(
                  'On-device scheduled reminders for your daily goals and reviews.',
                  style: textTheme.bodySmall,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            const SectionHeader(title: 'Learning reminders'),
            const SizedBox(height: AppSpacing.sm),
            LexivoraCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _ReminderToggleTile(
                    icon: Icons.menu_book_outlined,
                    title: 'Daily vocabulary reminder',
                    subtitle:
                        'Skips today once your 10-word session is complete.',
                    value: prefs.dailyVocabEnabled,
                    enabled: controlsEnabled,
                    onChanged: (value) => controller.updatePreferences(
                      prefs.copyWith(dailyVocabEnabled: value),
                    ),
                  ),
                  _TimeRow(
                    label: 'Vocabulary reminder time',
                    time: prefs.dailyVocabTime,
                    enabled: controlsEnabled && prefs.dailyVocabEnabled,
                    onTap: () => _pickTime(
                      initial: prefs.dailyVocabTime,
                      onSelected: (time) => controller.updatePreferences(
                        prefs.copyWith(dailyVocabTime: time),
                      ),
                    ),
                  ),
                  const _IndentDivider(),
                  _ReminderToggleTile(
                    icon: Icons.style_outlined,
                    title: 'Review reminder',
                    subtitle: 'Only reminds you when SM-2 reviews are due or upcoming.',
                    value: prefs.reviewEnabled,
                    enabled: controlsEnabled,
                    onChanged: (value) => controller.updatePreferences(
                      prefs.copyWith(reviewEnabled: value),
                    ),
                  ),
                  _TimeRow(
                    label: 'Review reminder time',
                    time: prefs.reviewTime,
                    enabled: controlsEnabled && prefs.reviewEnabled,
                    onTap: () => _pickTime(
                      initial: prefs.reviewTime,
                      onSelected: (time) => controller.updatePreferences(
                        prefs.copyWith(reviewTime: time),
                      ),
                    ),
                  ),
                  const _IndentDivider(),
                  _ReminderToggleTile(
                    icon: Icons.mic_none_rounded,
                    title: 'Speaking practice reminder',
                    subtitle: 'Optional daily reminder. Skips once you practice today.',
                    value: prefs.speakingEnabled,
                    enabled: controlsEnabled,
                    onChanged: (value) => controller.updatePreferences(
                      prefs.copyWith(speakingEnabled: value),
                    ),
                  ),
                  _TimeRow(
                    label: 'Speaking reminder time',
                    time: prefs.speakingTime,
                    enabled: controlsEnabled && prefs.speakingEnabled,
                    onTap: () => _pickTime(
                      initial: prefs.speakingTime,
                      onSelected: (time) => controller.updatePreferences(
                        prefs.copyWith(speakingTime: time),
                      ),
                    ),
                  ),
                  const _IndentDivider(),
                  _ReminderToggleTile(
                    icon: Icons.local_fire_department_outlined,
                    title: 'Streak reminder',
                    subtitle: 'Evening nudge only if today’s goal is still incomplete.',
                    value: prefs.streakEnabled,
                    enabled: controlsEnabled,
                    onChanged: (value) => controller.updatePreferences(
                      prefs.copyWith(streakEnabled: value),
                    ),
                  ),
                  _TimeRow(
                    label: 'Streak reminder time',
                    time: prefs.streakTime,
                    enabled: controlsEnabled && prefs.streakEnabled,
                    onTap: () => _pickTime(
                      initial: prefs.streakTime,
                      onSelected: (time) => controller.updatePreferences(
                        prefs.copyWith(streakTime: time),
                      ),
                    ),
                  ),
                  const _IndentDivider(),
                  _ReminderToggleTile(
                    icon: Icons.calendar_today_outlined,
                    title: 'Weekly challenge reminder',
                    subtitle: 'Optional reminder while your weekly goal is incomplete.',
                    value: prefs.weeklyChallengeEnabled,
                    enabled: controlsEnabled,
                    onChanged: (value) => controller.updatePreferences(
                      prefs.copyWith(weeklyChallengeEnabled: value),
                    ),
                  ),
                  _TimeRow(
                    label: 'Weekly challenge time',
                    time: prefs.weeklyChallengeTime,
                    enabled: controlsEnabled && prefs.weeklyChallengeEnabled,
                    onTap: () => _pickTime(
                      initial: prefs.weeklyChallengeTime,
                      onSelected: (time) => controller.updatePreferences(
                        prefs.copyWith(weeklyChallengeTime: time),
                      ),
                    ),
                  ),
                  const _IndentDivider(),
                  _ReminderToggleTile(
                    icon: Icons.flag_outlined,
                    title: '30-day challenge reminder',
                    subtitle: 'Optional reminder for incomplete days in your 30-day challenge.',
                    value: prefs.thirtyDayChallengeEnabled,
                    enabled: controlsEnabled,
                    onChanged: (value) => controller.updatePreferences(
                      prefs.copyWith(thirtyDayChallengeEnabled: value),
                    ),
                  ),
                  _TimeRow(
                    label: '30-day challenge time',
                    time: prefs.thirtyDayChallengeTime,
                    enabled: controlsEnabled && prefs.thirtyDayChallengeEnabled,
                    onTap: () => _pickTime(
                      initial: prefs.thirtyDayChallengeTime,
                      onSelected: (time) => controller.updatePreferences(
                        prefs.copyWith(thirtyDayChallengeTime: time),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            const SectionHeader(title: 'Quiet hours'),
            const SizedBox(height: AppSpacing.sm),
            LexivoraCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _ReminderToggleTile(
                    icon: Icons.bedtime_outlined,
                    title: 'Quiet hours',
                    subtitle:
                        'Delays any reminder scheduled inside this window.',
                    value: prefs.quietHours.enabled,
                    enabled: controlsEnabled,
                    onChanged: (value) => controller.updatePreferences(
                      prefs.copyWith(
                        quietHours: prefs.quietHours.copyWith(enabled: value),
                      ),
                    ),
                  ),
                  _TimeRow(
                    label: 'Quiet hours start',
                    time: prefs.quietHours.start,
                    enabled: controlsEnabled && prefs.quietHours.enabled,
                    onTap: () => _pickTime(
                      initial: prefs.quietHours.start,
                      onSelected: (time) => controller.updatePreferences(
                        prefs.copyWith(
                          quietHours: prefs.quietHours.copyWith(start: time),
                        ),
                      ),
                    ),
                  ),
                  _TimeRow(
                    label: 'Quiet hours end',
                    time: prefs.quietHours.end,
                    enabled: controlsEnabled && prefs.quietHours.enabled,
                    onTap: () => _pickTime(
                      initial: prefs.quietHours.end,
                      onSelected: (time) => controller.updatePreferences(
                        prefs.copyWith(
                          quietHours: prefs.quietHours.copyWith(end: time),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Note: Reminders use energy-efficient local alarms. Some Android '
              'battery savers may delay delivery slightly.',
              style: textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReminderToggleTile extends StatelessWidget {
  const _ReminderToggleTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return SwitchListTile(
      secondary: Icon(
        icon,
        size: 22,
        color: enabled ? AppColors.primary : AppColors.textMuted,
      ),
      title: Text(title, style: textTheme.titleSmall),
      subtitle: Text(subtitle, style: textTheme.bodySmall),
      value: value,
      onChanged: enabled ? onChanged : null,
    );
  }
}

class _TimeRow extends StatelessWidget {
  const _TimeRow({
    required this.label,
    required this.time,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final NotificationTimeOfDay time;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Semantics(
      button: enabled,
      label: '$label, ${time.format12h()}',
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            56,
            AppSpacing.xs,
            AppSpacing.md,
            AppSpacing.sm,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: textTheme.bodySmall?.copyWith(
                    color: enabled
                        ? AppColors.textSecondary
                        : AppColors.textMuted,
                  ),
                ),
              ),
              Text(
                time.format12h(),
                style: textTheme.labelMedium?.copyWith(
                  color: enabled ? AppColors.primary : AppColors.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: AppSpacing.xxs),
              Icon(
                Icons.schedule_rounded,
                size: 16,
                color: enabled ? AppColors.primary : AppColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IndentDivider extends StatelessWidget {
  const _IndentDivider();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(left: 56),
      child: Divider(height: 1),
    );
  }
}
