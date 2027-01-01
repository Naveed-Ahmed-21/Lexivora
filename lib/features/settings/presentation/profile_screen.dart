import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/lexivora_button.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/lexivora_progress_indicator.dart';
import '../../../core/widgets/lexivora_text_field.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/section_header.dart';
import '../../auth/application/auth_providers.dart';
import '../../onboarding/application/onboarding_controller.dart';
import '../../practice/application/achievement_providers.dart';
import '../../practice/application/learning_level_controller.dart';
import '../../practice/application/progress_providers.dart';
import '../../practice/application/recommendation_providers.dart';
import '../../practice/application/streak_challenge_providers.dart';
import '../../practice/domain/achievements_and_weekly.dart';
import '../../sync/application/sync_providers.dart';

/// Polished learner Profile screen showing real learning progress, editable
/// display name, and account status without ever exposing internal Firebase UIDs.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  Future<void> _showEditNameDialog(String currentName) async {
    final result = await showDialog<({String? cloudNote})>(
      context: context,
      builder: (_) => _EditDisplayNameDialog(initialName: currentName),
    );
    if (result != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.cloudNote ?? 'Display name saved on this device.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final onboarding = ref.watch(onboardingControllerProvider);
    final authState = ref.watch(authControllerProvider);
    final levelState = ref.watch(learningLevelProvider);
    final streak = ref.watch(effectiveStreakProvider);
    final challenge = ref.watch(thirtyDayChallengeProvider);
    final unlockedMap = ref.watch(unlockedAchievementsProvider);
    final progressAsync = ref.watch(progressSnapshotProvider);
    final mastery = ref.watch(vocabularyMasterySummaryProvider).asData?.value;
    final migration = ref.watch(migrationControllerProvider);
    final textTheme = Theme.of(context).textTheme;

    final displayName = onboarding.displayName.trim().isEmpty
        ? 'Guest learner'
        : onboarding.displayName.trim();
    final initials = _initialsFor(displayName);
    final progress = progressAsync.asData?.value;
    final reviewedWords = progress?.flashcardStats.reviewedWords ?? 0;
    final totalCatalogWords = progress?.flashcardStats.totalCatalogWords ?? 0;
    final practiceSessions = progress?.totalSessions ?? 0;
    final speakingAttempts = progress?.speakingStats.totalAttempts ?? 0;
    final totalAchievements = kAchievementDefinitions.length;
    final unlockedCount = unlockedMap.length;
    final hasAnyActivity =
        reviewedWords > 0 ||
        practiceSessions > 0 ||
        speakingAttempts > 0 ||
        streak.bestStreak > 0;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Profile')),
      body: ResponsivePage(
        padding: EdgeInsets.zero,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageHorizontal,
            AppSpacing.md,
            AppSpacing.pageHorizontal,
            AppSpacing.xl,
          ),
          children: [
            LexivoraCard(
              backgroundColor: AppColors.primary,
              borderColor: AppColors.primary,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: const BoxDecoration(
                      color: AppColors.accent,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      initials,
                      style: textTheme.titleLarge?.copyWith(
                        color: AppColors.primaryPressed,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayName,
                          style: textTheme.titleLarge?.copyWith(
                            color: AppColors.surface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          authState.isSignedIn
                              ? authState.user!.email
                              : 'Guest mode (stored on device)',
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.accent,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryPressed,
                            borderRadius: AppRadii.pillBorder,
                          ),
                          child: Text(
                            '${authState.isSignedIn ? "Signed in" : "Guest"} • '
                            '${levelState.level.label}',
                            style: textTheme.labelSmall?.copyWith(
                              color: AppColors.surface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Edit display name',
                    onPressed: () =>
                        _showEditNameDialog(onboarding.displayName),
                    icon: const Icon(
                      Icons.edit_outlined,
                      color: AppColors.surface,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            const SectionHeader(title: 'Learning summary'),
            const SizedBox(height: AppSpacing.sm),
            if (!hasAnyActivity && progressAsync.hasValue)
              const LexivoraCard(
                child: Text(
                  'No learning activity recorded yet. Complete a daily word, '
                  'flashcard review, quiz, or speaking exercise to see your '
                  'real progress here.',
                ),
              )
            else
              Column(
                children: [
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _StatTile(
                            label: 'Words reviewed',
                            value: '$reviewedWords',
                            caption: totalCatalogWords > 0
                                ? '${mastery?.masteredCount ?? 0} mastered • of $totalCatalogWords'
                                : 'flashcards',
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: _StatTile(
                            label: 'Current streak',
                            value: '${streak.currentStreak}',
                            caption: streak.bestStreak > 0
                                ? 'Best: ${streak.bestStreak} days'
                                : 'days',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _StatTile(
                            label: 'Practice sessions',
                            value: '$practiceSessions',
                            caption: 'quiz & matching',
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: _StatTile(
                            label: 'Speaking attempts',
                            value: '$speakingAttempts',
                            caption: 'saved locally',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            const SizedBox(height: AppSpacing.lg),
            const SectionHeader(title: 'Milestones'),
            const SizedBox(height: AppSpacing.sm),
            LexivoraCard(
              onTap: () => context.push(AppRoutes.challenge),
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '30-day challenge',
                          style: textTheme.titleSmall,
                        ),
                      ),
                      Text(
                        '${challenge.completedCount} / 30 days',
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.textMuted,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  LexivoraProgressBar(
                    value: challenge.progress,
                    height: 6,
                    fillColor: AppColors.primary,
                    semanticLabel:
                        '30-day challenge: ${challenge.completedCount} of 30 completed',
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            LexivoraCard(
              onTap: () => context.push(AppRoutes.progress),
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  const Icon(
                    Icons.emoji_events_outlined,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Achievements', style: textTheme.titleSmall),
                        const SizedBox(height: 2),
                        Text(
                          totalAchievements > 0
                              ? '$unlockedCount of $totalAchievements unlocked'
                              : 'No achievements unlocked yet',
                          style: textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textMuted,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            const SectionHeader(title: 'Account'),
            const SizedBox(height: AppSpacing.sm),
            LexivoraCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    authState.isSignedIn
                        ? 'Your progress stays on this device and can be backed '
                              'up to your cloud account.'
                        : 'You are learning in guest mode. All progress is '
                              'stored locally on this device.',
                    style: textTheme.bodySmall,
                  ),
                  if (authState.isSignedIn &&
                      migration.targetUid == authState.user!.uid) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Cloud backup status: ${migration.status.key.replaceAll('_', ' ')}',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  LexivoraSecondaryButton(
                    label: authState.isSignedIn
                        ? 'Manage account & sync'
                        : 'Sign in or back up progress',
                    icon: Icons.cloud_outlined,
                    onPressed: () => context.push(AppRoutes.account),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _initialsFor(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'L';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }
}

class _EditDisplayNameDialog extends ConsumerStatefulWidget {
  const _EditDisplayNameDialog({required this.initialName});

  final String initialName;

  @override
  ConsumerState<_EditDisplayNameDialog> createState() =>
      _EditDisplayNameDialogState();
}

class _EditDisplayNameDialogState
    extends ConsumerState<_EditDisplayNameDialog> {
  late final TextEditingController _controller;
  String? _errorText;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _errorText = null;
    });
    final validationError = await ref
        .read(onboardingControllerProvider.notifier)
        .updateProfileDisplayName(_controller.text);
    if (!mounted) return;
    if (validationError != null) {
      setState(() {
        _saving = false;
        _errorText = validationError;
      });
      return;
    }

    final user = ref.read(currentAuthUserProvider);
    String? cloudNote;
    if (user != null) {
      cloudNote = await ref
          .read(authControllerProvider.notifier)
          .updateDisplayName(_controller.text.trim());
    }
    if (mounted) {
      Navigator.of(context).pop((cloudNote: cloudNote));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text('Edit display name'),
      content: LexivoraTextField(
        controller: _controller,
        label: 'Display name',
        hintText: 'Enter your name (or leave blank)',
        errorText: _errorText,
        maxLength: 60,
        textInputAction: TextInputAction.done,
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _saving ? null : _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.caption,
  });

  final String label;
  final String value;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return LexivoraCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: textTheme.headlineMedium?.copyWith(
              color: AppColors.primary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(label, style: textTheme.titleSmall),
          Text(caption, style: textTheme.bodySmall),
        ],
      ),
    );
  }
}
