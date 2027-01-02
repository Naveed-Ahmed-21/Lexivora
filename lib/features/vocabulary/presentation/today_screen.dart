import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/utils/date_key.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/lexivora_progress_indicator.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/state_views.dart';
import '../../../shared/providers/app_providers.dart';
import '../../onboarding/application/onboarding_controller.dart';
import '../../practice/application/learning_level_controller.dart';
import '../../practice/application/recommendation_providers.dart';
import '../../practice/application/streak_challenge_providers.dart';
import '../../practice/domain/learning_recommendations.dart';
import '../../practice/domain/learning_streak_and_challenge.dart';
import '../../sync/application/account_hydration_controller.dart';
import '../application/meaning_language_controller.dart';
import '../application/vocabulary_providers.dart';
import '../domain/daily_session.dart';
import 'widgets/word_card.dart';

/// Today screen presenting the learner's stable 10-word daily session.
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hydration = ref.watch(accountHydrationProvider);
    if (hydration.status == HydrationStatus.dataLoading ||
        hydration.status == HydrationStatus.authLoading) {
      return const Scaffold(
        backgroundColor: AppColors.background,
        body: ResponsivePage(
          padding: EdgeInsets.zero,
          child: AppLoadingView(message: 'Restoring your account progress'),
        ),
      );
    }
    if (hydration.status == HydrationStatus.failed) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: ResponsivePage(
          padding: EdgeInsets.zero,
          child: AppErrorView(
            message:
                hydration.errorMessage ??
                'Could not restore your cloud progress right now.',
            onRetry: () =>
                ref.read(accountHydrationProvider.notifier).retryHydration(),
          ),
        ),
      );
    }

    final sessionAsync = ref.watch(dailySessionProvider);
    final onboarding = ref.watch(onboardingControllerProvider);
    final levelState = ref.watch(learningLevelProvider);
    final streak = ref.watch(effectiveStreakProvider);
    final challenge = ref.watch(thirtyDayChallengeProvider);
    final recommendations = ref.watch(learningRecommendationsProvider);
    final meaningLanguage = ref.watch(meaningLanguageProvider);
    final now = ref.watch(clockProvider)();
    final todayKey = DateKey.fromLocalDate(now);
    final dateLabel = DateFormat('EEEE, d MMMM').format(now);
    final textTheme = Theme.of(context).textTheme;

    final title = onboarding.displayName.isEmpty
        ? 'Today'
        : 'Today for ${onboarding.displayName}';

    return Scaffold(
      backgroundColor: AppColors.background,
      body: ResponsivePage(
        padding: EdgeInsets.zero,
        child: sessionAsync.when(
          loading: () => const AppLoadingView(message: 'Loading daily words'),
          error: (error, _) => AppErrorView(
            message: 'We could not load today’s words. Please try again.',
            onRetry: () => ref.read(dailySessionProvider.notifier).refresh(),
          ),
          data: (session) => RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () => ref.read(dailySessionProvider.notifier).refresh(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageHorizontal,
                AppSpacing.lg,
                AppSpacing.pageHorizontal,
                AppSpacing.xl,
              ),
              children: [
                if (hydration.syncWarningMessage != null) ...[
                  LexivoraCard(
                    backgroundColor: AppColors.surfaceMuted,
                    borderColor: AppColors.border,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.cloud_off_rounded,
                          size: 18,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            'Showing saved progress · Cloud sync offline',
                            style: textTheme.bodySmall,
                          ),
                        ),
                        TextButton(
                          onPressed: () => ref
                              .read(accountHydrationProvider.notifier)
                              .retryHydration(),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ] else if (hydration.isSyncingInBackground) ...[
                  Row(
                    children: [
                      const SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(strokeWidth: 1.8),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Flexible(
                        child: Text(
                          'Syncing cloud progress…',
                          style: textTheme.labelSmall?.copyWith(
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                ],
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(dateLabel, style: textTheme.bodySmall),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            title,
                            style: textTheme.headlineMedium,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Settings',
                      icon: const Icon(
                        Icons.settings_outlined,
                        color: AppColors.textPrimary,
                      ),
                      onPressed: () => context.push(AppRoutes.settings),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                _DailyProgressCard(session: session),
                const SizedBox(height: AppSpacing.md),
                _StreakAndChallengeCard(
                  streak: streak,
                  challenge: challenge,
                  todayKey: todayKey,
                  todayCompletedWords: session.completedCount,
                  onTap: () => context.push(AppRoutes.challenge),
                ),
                if (recommendations.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  _NextStepRecommendationCard(
                    recommendation: recommendations.first,
                    onAction: () => context.push(recommendations.first.route),
                    onDismiss: () => ref
                        .read(dismissedRecommendationsProvider.notifier)
                        .dismiss(recommendations.first.id),
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                SectionHeader(
                  title: 'Daily words',
                  subtitle: '${session.totalCount} words selected for today',
                  trailing: ActionChip(
                    label: Text(levelState.level.label),
                    tooltip: 'Change learning level',
                    onPressed: () => context.push(AppRoutes.learningLevel),
                    backgroundColor: AppColors.primaryTint,
                    labelStyle: textTheme.labelSmall?.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                    side: const BorderSide(color: AppColors.primary),
                    shape: const RoundedRectangleBorder(
                      borderRadius: AppRadii.pillBorder,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                if (session.words.isEmpty)
                  const AppEmptyView(
                    title: 'No words available',
                    message: 'Add vocabulary entries to begin a daily session.',
                  )
                else
                  ...session.words.map(
                    (word) => Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: WordCard(
                        word: word,
                        isCompleted: session.isWordCompleted(word.id),
                        showAudioButton: true,
                        meaningLanguage: meaningLanguage,
                        onTap: () =>
                            context.push(AppRoutes.wordDetailPath(word.id)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DailyProgressCard extends StatelessWidget {
  const _DailyProgressCard({required this.session});

  final DailySession session;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final remaining = session.totalCount - session.completedCount;
    final statusText = session.isComplete
        ? 'Daily goal complete'
        : remaining == 1
        ? '1 word remaining today'
        : '$remaining words remaining today';

    return LexivoraCard(
      backgroundColor: AppColors.primary,
      borderColor: AppColors.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              Text(
                '${session.completedCount}',
                style: textTheme.displayMedium?.copyWith(
                  color: AppColors.surface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  'of ${session.totalCount} learned',
                  style: textTheme.bodyLarge?.copyWith(color: AppColors.accent),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          LexivoraProgressBar(
            value: session.progress,
            height: 8,
            backgroundColor: AppColors.primaryPressed,
            fillColor: AppColors.accent,
            semanticLabel:
                'Daily progress: ${session.completedCount} of ${session.totalCount} words learned',
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            statusText,
            style: textTheme.bodyMedium?.copyWith(color: AppColors.surface),
          ),
        ],
      ),
    );
  }
}

class _StreakAndChallengeCard extends StatelessWidget {
  const _StreakAndChallengeCard({
    required this.streak,
    required this.challenge,
    required this.todayKey,
    required this.todayCompletedWords,
    required this.onTap,
  });

  final EffectiveStreak streak;
  final ThirtyDayChallengeState challenge;
  final String todayKey;
  final int todayCompletedWords;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final currentDay = challenge.currentDayNumber(todayDateKey: todayKey);
    final completedToday = challenge.hasCompletedOnDate(todayKey);
    final streakLabel = streak.currentStreak == 1
        ? '1-day streak'
        : '${streak.currentStreak}-day streak';
    final statusText = challenge.isComplete
        ? 'All 30 days completed'
        : completedToday
        ? 'Challenge day completed today'
        : '$todayCompletedWords/${ThirtyDayChallengeState.dailyWordTarget} words toward Day $currentDay';

    return LexivoraCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      semanticLabel:
          '$streakLabel. 30-day challenge: ${challenge.completedCount} of 30 completed. $statusText. Tap for challenge details.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.local_fire_department_outlined,
                size: 20,
                color: AppColors.primary,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xxs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      streakLabel,
                      style: textTheme.titleSmall?.copyWith(
                        color: AppColors.primary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      challenge.isComplete
                          ? '30/30 days'
                          : 'Day $currentDay of 30',
                      style: textTheme.bodySmall?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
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
          const SizedBox(height: AppSpacing.sm),
          LexivoraProgressBar(
            value: challenge.progress,
            height: 6,
            fillColor: AppColors.primary,
            semanticLabel:
                '30-day challenge progress: ${challenge.completedCount} of 30 days',
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(statusText, style: textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _NextStepRecommendationCard extends StatelessWidget {
  const _NextStepRecommendationCard({
    required this.recommendation,
    required this.onAction,
    required this.onDismiss,
  });

  final LearningRecommendation recommendation;
  final VoidCallback onAction;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return LexivoraCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Suggested next step',
                      style: textTheme.labelSmall?.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(recommendation.title, style: textTheme.titleSmall),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Dismiss suggestion',
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: AppColors.textMuted,
                ),
                onPressed: onDismiss,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(recommendation.reason, style: textTheme.bodySmall),
          const SizedBox(height: AppSpacing.xs),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.arrow_forward_rounded, size: 16),
              label: Text(recommendation.actionLabel),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
