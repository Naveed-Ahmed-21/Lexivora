import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/identity/identity_providers.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/section_header.dart';
import '../../auth/application/auth_providers.dart';
import '../../notifications/application/notification_providers.dart';
import '../../onboarding/application/onboarding_controller.dart';
import '../../practice/application/learning_level_controller.dart';
import '../../speaking/application/accent_controller.dart';
import '../../speaking/application/tts_voice_controller.dart';
import '../../sync/application/auto_sync_controller.dart';
import '../../sync/application/sync_providers.dart';
import '../../vocabulary/application/meaning_language_controller.dart';
import '../domain/app_info.dart';

/// Complete, honest Settings screen grouping Account, Learning Preferences,
/// App & Accessibility information, and Support / Legal pages.
///
/// Only displays genuinely implemented controls (dark mode remains noted as
/// unavailable; local reminders are fully configurable under Notifications).
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    final onboarding = ref.watch(onboardingControllerProvider);
    final levelState = ref.watch(learningLevelProvider);
    final accentAsync = ref.watch(accentSelectionProvider);
    final accentState = accentAsync.asData?.value;
    final voiceState = ref.watch(ttsVoiceSelectionProvider).asData?.value;
    final meaningLanguage = ref.watch(meaningLanguageProvider);
    final notificationState = ref.watch(notificationControllerProvider);
    final textTheme = Theme.of(context).textTheme;

    final displayName = onboarding.displayName.trim().isEmpty
        ? 'Guest learner'
        : onboarding.displayName.trim();

    final accentSubtitle = accentState?.summaryLabel ?? 'Check device voices';
    final voiceSubtitle =
        voiceState?.effectiveVoice?.displayLabel ??
        'System default English voice';

    final meaningSubtitle = meaningLanguage.code == 'en'
        ? 'English'
        : '${meaningLanguage.englishLabel} (${meaningLanguage.nativeLabel})';

    final notificationSubtitle =
        notificationState.permissionState.isDeniedOrBlocked
        ? 'Permission blocked — open to fix'
        : !notificationState.preferences.masterEnabled
        ? 'Off — local reminders disabled'
        : notificationState.scheduledCount == 0
        ? 'On — no upcoming reminders needed'
        : notificationState.scheduledCount == 1
        ? 'On — 1 reminder scheduled'
        : 'On — ${notificationState.scheduledCount} reminders scheduled';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Settings')),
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
            const SectionHeader(title: 'Account'),
            const SizedBox(height: AppSpacing.sm),
            _SettingsGroup(
              children: [
                _SettingsRow(
                  icon: Icons.person_outline_rounded,
                  title: 'Profile',
                  subtitle: displayName,
                  onTap: () => context.push(AppRoutes.profile),
                ),
                const _RowDivider(),
                _SettingsRow(
                  icon: Icons.cloud_outlined,
                  title: 'Account & cloud sync',
                  subtitle: authState.isSignedIn
                      ? authState.user!.email
                      : 'Guest mode — optional backup',
                  onTap: () => context.push(AppRoutes.account),
                ),
                const _RowDivider(),
                _SettingsRow(
                  icon: authState.isSignedIn
                      ? Icons.logout_rounded
                      : Icons.login_rounded,
                  title: authState.isSignedIn ? 'Sign out' : 'Sign in',
                  subtitle: authState.isSignedIn
                      ? 'Keep all learning progress on this device'
                      : 'Optional cloud account',
                  onTap: authState.isBusy
                      ? null
                      : () async {
                          if (authState.isSignedIn) {
                            await ref
                                .read(guestSessionProvider.notifier)
                                .deactivateGuestMode();
                            ref
                                .read(autoSyncProvider.notifier)
                                .resetForSignOut();
                            ref
                                .read(migrationControllerProvider.notifier)
                                .resetForSignOut();
                            final signedOut = await ref
                                .read(authControllerProvider.notifier)
                                .signOut();
                            if (signedOut && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Signed out. Your cloud backup remains '
                                    'safe.',
                                  ),
                                ),
                              );
                              context.go(AppRoutes.authEntry);
                            }
                          } else {
                            context.push(AppRoutes.account);
                          }
                        },
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            const SectionHeader(title: 'Learning preferences'),
            const SizedBox(height: AppSpacing.sm),
            _SettingsGroup(
              children: [
                _SettingsRow(
                  icon: Icons.school_outlined,
                  title: 'Learning level',
                  subtitle: levelState.hasExplicitSelection
                      ? levelState.level.label
                      : '${levelState.level.label} (default)',
                  onTap: () => context.push(AppRoutes.learningLevel),
                ),
                const _RowDivider(),
                const _SettingsRow(
                  icon: Icons.flag_outlined,
                  title: 'Daily vocabulary goal',
                  subtitle: '${AppInfo.dailyWordGoal} words per day (fixed)',
                ),
                const _RowDivider(),
                _SettingsRow(
                  icon: Icons.translate_rounded,
                  title: 'Preferred meaning language',
                  subtitle: meaningSubtitle,
                  onTap: () => context.push(AppRoutes.meaningLanguage),
                ),
                const _RowDivider(),
                _SettingsRow(
                  icon: Icons.record_voice_over_outlined,
                  title: 'Pronunciation accent',
                  subtitle: accentSubtitle,
                  onTap: () => context.push(AppRoutes.speakingAccent),
                ),
                const _RowDivider(),
                _SettingsRow(
                  icon: Icons.graphic_eq_rounded,
                  title: 'Text-to-speech voice',
                  subtitle: voiceSubtitle,
                  onTap: () => context.push(AppRoutes.speakingAccent),
                ),
                const _RowDivider(),
                _SettingsRow(
                  icon: Icons.notifications_outlined,
                  title: 'Notifications',
                  subtitle: notificationSubtitle,
                  onTap: () => context.push(AppRoutes.notifications),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            const SectionHeader(title: 'App & accessibility'),
            const SizedBox(height: AppSpacing.sm),
            const _SettingsGroup(
              children: [
                _SettingsRow(
                  icon: Icons.wb_sunny_outlined,
                  title: 'Appearance',
                  subtitle:
                      'High-contrast warm light theme (dark mode not yet '
                      'available)',
                ),
                _RowDivider(),
                _SettingsRow(
                  icon: Icons.accessibility_new_rounded,
                  title: 'Text size & accessibility',
                  subtitle:
                      'Uses your device font size and screen-reader settings',
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            const SectionHeader(title: 'Support & information'),
            const SizedBox(height: AppSpacing.sm),
            _SettingsGroup(
              children: [
                _SettingsRow(
                  icon: Icons.privacy_tip_outlined,
                  title: 'Privacy Policy',
                  onTap: () => context.push(AppRoutes.privacyPolicy),
                ),
                const _RowDivider(),
                _SettingsRow(
                  icon: Icons.description_outlined,
                  title: 'Terms and Conditions',
                  onTap: () => context.push(AppRoutes.terms),
                ),
                const _RowDivider(),
                _SettingsRow(
                  icon: Icons.gavel_outlined,
                  title: 'Legal notices',
                  subtitle: 'Third-party software and dictionary credits',
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: AppInfo.appName,
                    applicationVersion: AppInfo.versionLabel,
                    applicationLegalese:
                        'Third-party dependency, font (Inter OFL), and lexical '
                        'pronunciation notices: open-dict-data/ipa-dict en_US '
                        '(MIT License; CMUdict-IPA) and selected Wiktionary / '
                        'Free Dictionary API entries (CC BY-SA 3.0).',
                  ),
                ),
                const _RowDivider(),
                _SettingsRow(
                  icon: Icons.info_outline_rounded,
                  title: 'About Articulation',
                  onTap: () => context.push(AppRoutes.about),
                ),
                const _RowDivider(),
                const _SettingsRow(
                  icon: Icons.tag_rounded,
                  title: 'Version',
                  subtitle: AppInfo.versionLabel,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Center(
              child: Text(
                '${AppInfo.appName} • ${AppInfo.tagline}',
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LexivoraCard(
      padding: EdgeInsets.zero,
      child: Column(children: children),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      button: onTap != null,
      label: subtitle == null ? title : '$title, $subtitle',
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadii.cardBorder,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppSpacing.minTouchTarget + 8,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm + 4,
            ),
            child: Row(
              children: [
                Icon(icon, size: 22, color: AppColors.primary),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: textTheme.titleSmall),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(subtitle!, style: textTheme.bodySmall),
                      ],
                    ],
                  ),
                ),
                if (onTap != null) ...[
                  const SizedBox(width: AppSpacing.xs),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textMuted,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RowDivider extends StatelessWidget {
  const _RowDivider();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(left: 54),
      child: Divider(height: 1),
    );
  }
}
