import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/lexivora_progress_indicator.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/state_views.dart';
import '../../../shared/providers/app_providers.dart';
import '../application/achievement_providers.dart';
import '../application/learning_level_controller.dart';
import '../application/progress_providers.dart';
import '../application/quiz_providers.dart';
import '../application/recommendation_providers.dart';
import '../application/review_providers.dart';
import '../application/streak_challenge_providers.dart';
import '../../speaking/application/speaking_providers.dart';
import '../../speaking/domain/speaking_models.dart';
import '../domain/achievements_and_weekly.dart';
import '../domain/learning_streak_and_challenge.dart';
import '../domain/progress_aggregator.dart';
import '../domain/progress_analytics.dart';
import '../domain/quiz_models.dart';
import '../domain/vocabulary_mastery.dart';

/// Displays real learning progress, visualizations, and persisted session
/// history across daily vocabulary, flashcards, MCQ, matching, and sentence
/// completion.
class ProgressDashboardScreen extends ConsumerWidget {
  const ProgressDashboardScreen({super.key});

  void _handleBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.practice);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshotAsync = ref.watch(progressSnapshotProvider);
    final levelState = ref.watch(learningLevelProvider);
    final streak = ref.watch(effectiveStreakProvider);
    final challenge = ref.watch(thirtyDayChallengeProvider);
    final weeklyChallenge = ref.watch(weeklyChallengeProvider);
    final achievements = ref.watch(achievementProgressListProvider);
    final unlockedCount = achievements.where((a) => a.isUnlocked).length;
    final masteryAsync = ref.watch(vocabularyMasterySummaryProvider);
    final selectedRange = ref.watch(analyticsRangeProvider);
    final analyticsAsync = ref.watch(windowedAnalyticsProvider);
    final now = ref.watch(clockProvider)();
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => _handleBack(context),
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('Progress'),
      ),
      body: ResponsivePage(
        safeTop: false,
        padding: EdgeInsets.zero,
        child: snapshotAsync.when(
          loading: () => const AppLoadingView(message: 'Loading progress'),
          error: (error, _) {
            final message = error is AppFailure
                ? error.message
                : 'We could not load your learning progress right now.';
            return AppErrorView(
              message: message,
              onRetry: () {
                ref.invalidate(reviewRecordsProvider);
                ref.invalidate(quizAttemptsProvider);
                ref.invalidate(speakingAttemptsProvider);
                ref.invalidate(progressSnapshotProvider);
              },
            );
          },
          data: (snapshot) => RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () async {
              ref.invalidate(reviewRecordsProvider);
              ref.invalidate(quizAttemptsProvider);
              ref.invalidate(speakingAttemptsProvider);
              await ref.read(progressSnapshotProvider.future);
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageHorizontal,
                AppSpacing.sm,
                AppSpacing.pageHorizontal,
                AppSpacing.xl,
              ),
              children: [
                _OverviewCard(
                  snapshot: snapshot,
                  levelLabel: levelState.hasExplicitSelection
                      ? levelState.level.label
                      : '${levelState.level.label} (default)',
                ),
                const SizedBox(height: AppSpacing.lg),
                const SectionHeader(
                  title: 'Vocabulary mastery',
                  subtitle: 'Based on real spaced-repetition recall history',
                ),
                const SizedBox(height: AppSpacing.sm),
                _VocabularyMasteryCard(
                  summary:
                      masteryAsync.asData?.value ??
                      VocabularyMasterySummary.empty,
                ),
                const SizedBox(height: AppSpacing.lg),
                const SectionHeader(
                  title: 'Practice analytics',
                  subtitle: 'Filter real recorded activity by timeframe',
                ),
                const SizedBox(height: AppSpacing.sm),
                _WindowedAnalyticsCard(
                  selectedRange: selectedRange,
                  analytics: analyticsAsync.asData?.value,
                  onSelectRange: (range) =>
                      ref.read(analyticsRangeProvider.notifier).select(range),
                ),
                const SizedBox(height: AppSpacing.lg),
                SectionHeader(
                  title: 'Streaks & 30-day challenge',
                  trailing: TextButton(
                    onPressed: () => context.push(AppRoutes.challenge),
                    child: const Text('View challenge'),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                _StreakChallengeCard(
                  streak: streak,
                  challenge: challenge,
                  onTap: () => context.push(AppRoutes.challenge),
                ),
                const SizedBox(height: AppSpacing.lg),
                const SectionHeader(
                  title: 'Weekly challenge',
                  subtitle: 'Monday to Sunday (local time)',
                ),
                const SizedBox(height: AppSpacing.sm),
                _WeeklyChallengeCard(challenge: weeklyChallenge, now: now),
                const SizedBox(height: AppSpacing.lg),
                SectionHeader(
                  title: 'Achievements',
                  subtitle: '$unlockedCount / ${achievements.length} unlocked',
                ),
                const SizedBox(height: AppSpacing.sm),
                _AchievementsSection(
                  achievements: achievements,
                  onOpenDetail: (achievementId) => context.push(
                    AppRoutes.achievementDetailPath(achievementId),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                const SectionHeader(
                  title: 'Flashcard reviews',
                  subtitle: 'Tracked separately from quiz sessions',
                ),
                const SizedBox(height: AppSpacing.sm),
                _FlashcardStatsCard(stats: snapshot.flashcardStats),
                const SizedBox(height: AppSpacing.lg),
                SectionHeader(
                  title: 'Speaking practice',
                  subtitle:
                      'Transcript match rate is not pronunciation accuracy',
                  trailing: TextButton(
                    onPressed: () => context.push(AppRoutes.speakingHistory),
                    child: const Text('History'),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                _SpeakingStatsCard(
                  stats: snapshot.speakingStats,
                  recent: snapshot.recentSpeakingAttempts,
                  onOpenHistory: () => context.push(AppRoutes.speakingHistory),
                ),
                const SizedBox(height: AppSpacing.lg),
                const SectionHeader(
                  title: 'Recent 7-day activity',
                  subtitle: 'Completed quiz, matching, and sentence sessions',
                ),
                const SizedBox(height: AppSpacing.sm),
                _RecentActivityChart(days: snapshot.recentDailyActivity),
                const SizedBox(height: AppSpacing.lg),
                const SectionHeader(
                  title: 'Accuracy trend',
                  subtitle: 'Recent completed sessions (oldest to newest)',
                ),
                const SizedBox(height: AppSpacing.sm),
                _AccuracyTrendCard(attempts: snapshot.accuracyTrend),
                const SizedBox(height: AppSpacing.lg),
                const SectionHeader(title: 'Activity breakdown'),
                const SizedBox(height: AppSpacing.sm),
                _ActivityBreakdownCard(
                  performances: [
                    snapshot.mcqPerformance,
                    snapshot.matchingPerformance,
                    snapshot.sentencePerformance,
                  ],
                  totalSessions: snapshot.totalSessions,
                ),
                const SizedBox(height: AppSpacing.lg),
                SectionHeader(
                  title: 'Session history',
                  subtitle: snapshot.sessionHistory.isEmpty
                      ? 'No completed practice sessions yet'
                      : '${snapshot.sessionHistory.length} completed',
                ),
                const SizedBox(height: AppSpacing.sm),
                if (snapshot.sessionHistory.isEmpty)
                  LexivoraCard(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Text(
                      'Complete a multiple-choice quiz, matching round, or sentence-completion set to see your session history here.',
                      style: textTheme.bodyMedium,
                    ),
                  )
                else
                  ...snapshot.sessionHistory.map(
                    (attempt) => Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: _SessionHistoryRow(
                        attempt: attempt,
                        onTap: () => context.push(
                          AppRoutes.sessionDetailPath(attempt.attemptId),
                        ),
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

class _VocabularyMasteryCard extends StatelessWidget {
  const _VocabularyMasteryCard({required this.summary});

  final VocabularyMasterySummary summary;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return LexivoraCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.sm,
            children: [
              _CompactStat(
                label: 'Mastered',
                value: '${summary.masteredCount}',
                textTheme: textTheme,
              ),
              _CompactStat(
                label: 'Familiar',
                value: '${summary.familiarCount}',
                textTheme: textTheme,
              ),
              _CompactStat(
                label: 'Learning',
                value: '${summary.learningCount}',
                textTheme: textTheme,
              ),
              _CompactStat(
                label: 'New',
                value: '${summary.newCount}',
                textTheme: textTheme,
              ),
              _CompactStat(
                label: 'Due now',
                value: '${summary.dueCount}',
                textTheme: textTheme,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          LexivoraProgressBar(
            value: summary.masteredRatio,
            height: 6,
            fillColor: AppColors.primary,
            semanticLabel:
                '${summary.masteredCount} of ${summary.totalWords} words mastered',
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${summary.masteredCount} of ${summary.totalWords} words mastered '
            '(opening a word never marks it mastered).',
            style: textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _WindowedAnalyticsCard extends StatelessWidget {
  const _WindowedAnalyticsCard({
    required this.selectedRange,
    required this.analytics,
    required this.onSelectRange,
  });

  final AnalyticsRange selectedRange;
  final WindowedAnalyticsSnapshot? analytics;
  final ValueChanged<AnalyticsRange> onSelectRange;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return LexivoraCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final range in AnalyticsRange.values)
                ChoiceChip(
                  label: Text(range.label),
                  selected: range == selectedRange,
                  onSelected: (_) => onSelectRange(range),
                  selectedColor: AppColors.primaryTint,
                  labelStyle: textTheme.labelSmall?.copyWith(
                    color: range == selectedRange
                        ? AppColors.primary
                        : AppColors.textSecondary,
                    fontWeight: range == selectedRange
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                  side: BorderSide(
                    color: range == selectedRange
                        ? AppColors.primary
                        : AppColors.border,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (analytics == null)
            Text('Loading analytics...', style: textTheme.bodySmall)
          else
            Wrap(
              spacing: AppSpacing.lg,
              runSpacing: AppSpacing.sm,
              children: [
                _CompactStat(
                  label: 'Practice sessions',
                  value: '${analytics!.practiceSessions}',
                  textTheme: textTheme,
                ),
                _CompactStat(
                  label: 'Quiz accuracy',
                  value: analytics!.accuracyPercent == null
                      ? '—'
                      : '${analytics!.accuracyPercent}%',
                  textTheme: textTheme,
                ),
                _CompactStat(
                  label: 'Speaking sessions',
                  value: '${analytics!.speakingSessions}',
                  textTheme: textTheme,
                ),
                _CompactStat(
                  label: 'Speaking time',
                  value: analytics!.formattedSpeakingDuration,
                  textTheme: textTheme,
                ),
                _CompactStat(
                  label: 'Active days',
                  value: '${analytics!.activeDays}',
                  textTheme: textTheme,
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _StreakChallengeCard extends StatelessWidget {
  const _StreakChallengeCard({
    required this.streak,
    required this.challenge,
    required this.onTap,
  });

  final EffectiveStreak streak;
  final ThirtyDayChallengeState challenge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return LexivoraCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      semanticLabel:
          'Current streak ${streak.currentStreak} days, best streak ${streak.bestStreak} days. 30-day challenge: ${challenge.completedCount} completed, ${challenge.remainingDays} remaining. Tap to open challenge details.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.sm,
            children: [
              _CompactStat(
                label: 'Current streak',
                value: streak.currentStreak == 1
                    ? '1 day'
                    : '${streak.currentStreak} days',
                textTheme: textTheme,
              ),
              _CompactStat(
                label: 'Best streak',
                value: streak.bestStreak == 1
                    ? '1 day'
                    : '${streak.bestStreak} days',
                textTheme: textTheme,
              ),
              _CompactStat(
                label: 'Completed days',
                value: '${challenge.completedCount}',
                textTheme: textTheme,
              ),
              _CompactStat(
                label: 'Remaining days',
                value: '${challenge.remainingDays}',
                textTheme: textTheme,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          LexivoraProgressBar(
            value: challenge.progress,
            height: 6,
            fillColor: AppColors.primary,
            semanticLabel:
                '30-day challenge progress: ${challenge.completedCount} of 30 days completed',
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            challenge.isComplete
                ? '30 of 30 challenge days complete'
                : '${challenge.completedCount} of 30 challenge days completed',
            style: textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _WeeklyChallengeCard extends StatelessWidget {
  const _WeeklyChallengeCard({required this.challenge, required this.now});

  final WeeklyChallengeState challenge;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final def = challenge.definition;
    final remaining = LocalWeekHelper.remainingDaysAfterToday(now);
    final remainingText = switch (remaining) {
      0 => 'Ends today',
      1 => '1 day left this week',
      _ => '$remaining days left this week',
    };
    final completed = challenge.isComplete;

    return LexivoraCard(
      backgroundColor: completed ? AppColors.primaryTint : AppColors.surface,
      borderColor: completed ? AppColors.primary : AppColors.border,
      padding: const EdgeInsets.all(AppSpacing.md),
      semanticLabel:
          '${def.title}. ${challenge.clampedCount} of ${challenge.targetCount}. '
          '${completed ? "Completed." : remainingText}',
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
                    Text(def.title, style: textTheme.titleSmall),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(def.description, style: textTheme.bodySmall),
                  ],
                ),
              ),
              if (completed) ...[
                const SizedBox(width: AppSpacing.sm),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xxs,
                  ),
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: AppRadii.controlBorder,
                  ),
                  child: Text(
                    'Completed',
                    style: textTheme.labelSmall?.copyWith(
                      color: AppColors.surface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          LexivoraProgressBar(
            value: challenge.progress,
            height: 6,
            fillColor: AppColors.primary,
            semanticLabel:
                'Weekly challenge progress: ${challenge.clampedCount} of ${challenge.targetCount}',
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xxs,
            children: [
              Text(
                '${challenge.clampedCount} / ${challenge.targetCount}',
                style: textTheme.bodySmall?.copyWith(
                  color: completed ? AppColors.primary : AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                completed ? 'Goal reached for this week' : remainingText,
                style: textTheme.bodySmall,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AchievementsSection extends StatelessWidget {
  const _AchievementsSection({
    required this.achievements,
    required this.onOpenDetail,
  });

  final List<AchievementProgress> achievements;
  final ValueChanged<String> onOpenDetail;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    if (achievements.isEmpty) {
      return LexivoraCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Text(
          'No achievements are available right now.',
          style: textTheme.bodyMedium,
        ),
      );
    }

    return Column(
      children: [
        for (var i = 0; i < achievements.length; i++) ...[
          if (i > 0) const SizedBox(height: AppSpacing.sm),
          _AchievementRowCard(
            progress: achievements[i],
            onTap: () => onOpenDetail(achievements[i].definition.id),
          ),
        ],
      ],
    );
  }
}

class _AchievementRowCard extends StatelessWidget {
  const _AchievementRowCard({required this.progress, required this.onTap});

  final AchievementProgress progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final def = progress.definition;
    final unlocked = progress.isUnlocked;

    return LexivoraCard(
      onTap: onTap,
      backgroundColor: unlocked ? AppColors.primaryTint : AppColors.surface,
      borderColor: unlocked ? AppColors.primary : AppColors.border,
      padding: const EdgeInsets.all(AppSpacing.md),
      semanticLabel:
          '${def.title}, ${unlocked ? "unlocked" : "locked"}, '
          '${progress.clampedCurrent} of ${progress.target}. Tap for details.',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: unlocked ? AppColors.primary : AppColors.surfaceMuted,
              borderRadius: AppRadii.controlBorder,
            ),
            child: Icon(
              unlocked
                  ? Icons.workspace_premium_rounded
                  : Icons.lock_outline_rounded,
              size: 20,
              color: unlocked ? AppColors.surface : AppColors.textMuted,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xxs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      def.title,
                      style: textTheme.titleSmall?.copyWith(
                        color: unlocked
                            ? AppColors.primary
                            : AppColors.textPrimary,
                      ),
                    ),
                    Text(def.category.label, style: textTheme.labelSmall),
                  ],
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  def.unlockCondition,
                  style: textTheme.bodySmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (unlocked) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    progress.unlockedAt == null
                        ? 'Unlocked'
                        : 'Unlocked · ${DateFormat('d MMM y').format(progress.unlockedAt!)}',
                    style: textTheme.labelSmall?.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    children: [
                      Expanded(
                        child: LexivoraProgressBar(
                          value: progress.ratio,
                          height: 4,
                          fillColor: AppColors.primary,
                          semanticLabel:
                              '${progress.clampedCurrent} of ${progress.target}',
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        '${progress.clampedCurrent}/${progress.target}',
                        style: textTheme.labelSmall?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Icon(
            unlocked ? Icons.check_circle_rounded : Icons.chevron_right_rounded,
            size: 20,
            color: unlocked ? AppColors.primary : AppColors.textMuted,
          ),
        ],
      ),
    );
  }
}

class _CompactStat extends StatelessWidget {
  const _CompactStat({
    required this.label,
    required this.value,
    required this.textTheme,
  });

  final String label;
  final String value;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: textTheme.bodySmall),
        const SizedBox(height: 2),
        Text(
          value,
          style: textTheme.titleMedium?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({required this.snapshot, required this.levelLabel});

  final ProgressSnapshot snapshot;
  final String levelLabel;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final accuracyText = snapshot.overallAccuracyPercent == null
        ? '—'
        : '${snapshot.overallAccuracyPercent}%';

    return LexivoraCard(
      backgroundColor: AppColors.primary,
      borderColor: AppColors.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.md,
            children: [
              _OverviewMetric(
                label: 'Reviewed words',
                value: '${snapshot.flashcardStats.reviewedWords}',
                textTheme: textTheme,
              ),
              _OverviewMetric(
                label: 'Sessions',
                value: '${snapshot.totalSessions}',
                textTheme: textTheme,
              ),
              _OverviewMetric(
                label: 'Overall accuracy',
                value: accuracyText,
                textTheme: textTheme,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          const Divider(color: AppColors.primaryPressed),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xs,
            children: [
              Text(
                'Level: $levelLabel',
                style: textTheme.bodySmall?.copyWith(color: AppColors.accent),
              ),
              Text(
                'Marked learned today: ${snapshot.todayLearnedCount}',
                style: textTheme.bodySmall?.copyWith(color: AppColors.surface),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OverviewMetric extends StatelessWidget {
  const _OverviewMetric({
    required this.label,
    required this.value,
    required this.textTheme,
  });

  final String label;
  final String value;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: textTheme.headlineMedium?.copyWith(
            color: AppColors.surface,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          label,
          style: textTheme.bodySmall?.copyWith(color: AppColors.accent),
        ),
      ],
    );
  }
}

class _FlashcardStatsCard extends StatelessWidget {
  const _FlashcardStatsCard({required this.stats});

  final FlashcardStats stats;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return LexivoraCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.sm,
            children: [
              _StatPair(
                label: 'Words reviewed',
                value: '${stats.reviewedWords} / ${stats.totalCatalogWords}',
                textTheme: textTheme,
              ),
              _StatPair(
                label: 'Total reviews',
                value: '${stats.totalReviews}',
                textTheme: textTheme,
              ),
              _StatPair(
                label: 'Due now',
                value: '${stats.dueNowCount}',
                textTheme: textTheme,
              ),
              _StatPair(
                label: 'Scheduled',
                value: '${stats.scheduledCount}',
                textTheme: textTheme,
              ),
              _StatPair(
                label: 'Lapses (Again)',
                value: '${stats.totalLapses}',
                textTheme: textTheme,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'A reviewed word is not marked mastered until sustained recall is confirmed over time.',
            style: textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _SpeakingStatsCard extends StatelessWidget {
  const _SpeakingStatsCard({
    required this.stats,
    required this.recent,
    required this.onOpenHistory,
  });

  final SpeakingStats stats;
  final List<SpeakingAttempt> recent;
  final VoidCallback onOpenHistory;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final matchText = stats.transcriptionMatchPercent == null
        ? '—'
        : '${stats.transcriptionMatchPercent}%';

    return LexivoraCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.sm,
            children: [
              _StatPair(
                label: 'Speaking sessions',
                value: '${stats.completedSessions}',
                textTheme: textTheme,
              ),
              _StatPair(
                label: 'Total attempts',
                value: '${stats.totalAttempts}',
                textTheme: textTheme,
              ),
              _StatPair(
                label: 'Words practiced',
                value: '${stats.wordsPracticedCount}',
                textTheme: textTheme,
              ),
              _StatPair(
                label: 'Match rate',
                value: matchText,
                textTheme: textTheme,
              ),
            ],
          ),
          if (recent.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            const Divider(),
            const SizedBox(height: AppSpacing.sm),
            for (final attempt in recent.take(3)) ...[
              InkWell(
                onTap: onOpenHistory,
                borderRadius: AppRadii.controlBorder,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              attempt.expectedText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Text(
                              '${attempt.exerciseType.label} · ${attempt.statusLabel}',
                              style: textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: AppColors.textMuted,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ] else ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Complete a speaking exercise to track words practiced and transcript comparisons.',
              style: textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Match rate compares speech-to-text output with target words and '
            'sentences only; open-ended conversations are excluded and it is '
            'not a pronunciation score.',
            style: textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _StatPair extends StatelessWidget {
  const _StatPair({
    required this.label,
    required this.value,
    required this.textTheme,
  });

  final String label;
  final String value;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: textTheme.titleMedium?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(label, style: textTheme.bodySmall),
      ],
    );
  }
}

class _RecentActivityChart extends StatelessWidget {
  const _RecentActivityChart({required this.days});

  final List<DailyActivityCount> days;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final maxCount = days.fold<int>(
      0,
      (current, day) => max(current, day.sessionCount),
    );

    return LexivoraCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: days.map((day) {
              final ratio = maxCount == 0 ? 0.0 : day.sessionCount / maxCount;
              final barHeight = day.sessionCount == 0
                  ? 4.0
                  : max(12.0, ratio * 72.0);
              final label = DateFormat('E').format(day.date).substring(0, 1);

              return Expanded(
                child: Semantics(
                  label:
                      '${DateFormat('EEEE, d MMM').format(day.date)}: ${day.sessionCount} sessions',
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${day.sessionCount}',
                        style: textTheme.labelSmall?.copyWith(
                          color: day.sessionCount > 0
                              ? AppColors.textPrimary
                              : AppColors.textMuted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      SizedBox(
                        height: 76,
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: Container(
                            width: 18,
                            height: barHeight,
                            decoration: BoxDecoration(
                              color: day.sessionCount > 0
                                  ? AppColors.primary
                                  : AppColors.border,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(6),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(label, style: textTheme.labelSmall),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          if (maxCount == 0) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'No completed practice sessions in the last 7 days.',
              style: textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class _AccuracyTrendCard extends StatelessWidget {
  const _AccuracyTrendCard({required this.attempts});

  final List<QuizAttempt> attempts;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    if (attempts.isEmpty) {
      return LexivoraCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Text(
          'Complete a practice session to start tracking your accuracy trend.',
          style: textTheme.bodyMedium,
        ),
      );
    }

    return LexivoraCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: attempts.map((attempt) {
          final percent = attempt.accuracyPercent;
          final barHeight = max(8.0, (percent / 100.0) * 68.0);
          final shortDate = DateFormat('d/M').format(attempt.completedAt);

          return Expanded(
            child: Semantics(
              label:
                  '${PracticeActivityType.fromQuizId(attempt.quizId).label} on $shortDate: $percent%',
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$percent%',
                    style: textTheme.labelSmall?.copyWith(
                      fontSize: 11,
                      color: AppColors.textPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  SizedBox(
                    height: 72,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Container(
                        width: 18,
                        height: barHeight,
                        decoration: BoxDecoration(
                          color: percent >= 70
                              ? AppColors.primary
                              : AppColors.accent,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(6),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    shortDate,
                    style: textTheme.labelSmall?.copyWith(fontSize: 11),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _ActivityBreakdownCard extends StatelessWidget {
  const _ActivityBreakdownCard({
    required this.performances,
    required this.totalSessions,
  });

  final List<ActivityPerformance> performances;
  final int totalSessions;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return LexivoraCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        children: [
          for (var i = 0; i < performances.length; i++) ...[
            if (i > 0) ...[
              const SizedBox(height: AppSpacing.md),
              const Divider(),
              const SizedBox(height: AppSpacing.md),
            ],
            _BreakdownEntry(
              performance: performances[i],
              share: totalSessions == 0
                  ? 0.0
                  : performances[i].sessionCount / totalSessions,
              textTheme: textTheme,
            ),
          ],
        ],
      ),
    );
  }
}

class _BreakdownEntry extends StatelessWidget {
  const _BreakdownEntry({
    required this.performance,
    required this.share,
    required this.textTheme,
  });

  final ActivityPerformance performance;
  final double share;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    final accuracyText = performance.accuracyPercent == null
        ? '—'
        : '${performance.accuracyPercent}%';
    final countText = performance.sessionCount == 1
        ? '1 session'
        : '${performance.sessionCount} sessions';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(performance.type.label, style: textTheme.titleSmall),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              accuracyText,
              style: textTheme.titleSmall?.copyWith(
                color: performance.accuracyPercent == null
                    ? AppColors.textMuted
                    : AppColors.primary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        LexivoraProgressBar(
          value: share,
          height: 6,
          semanticLabel:
              '${performance.type.label}: $countText, accuracy $accuracyText',
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          performance.totalQuestions == 0
              ? countText
              : '$countText · ${performance.totalScore}/${performance.totalQuestions} correct',
          style: textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _SessionHistoryRow extends StatelessWidget {
  const _SessionHistoryRow({required this.attempt, required this.onTap});

  final QuizAttempt attempt;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final type = PracticeActivityType.fromQuizId(attempt.quizId);
    final timestamp = DateFormat('d MMM y · HH:mm').format(attempt.completedAt);

    return LexivoraCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      semanticLabel:
          '${type.label} on $timestamp, score ${attempt.score} of ${attempt.totalQuestions}, ${attempt.accuracyPercent}%',
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(type.label, style: textTheme.titleSmall),
                const SizedBox(height: AppSpacing.xxs),
                Text(timestamp, style: textTheme.bodySmall),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Completed · ${attempt.score}/${attempt.totalQuestions} (${attempt.accuracyPercent}%)',
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.primary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
        ],
      ),
    );
  }
}
