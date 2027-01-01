import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/utils/date_key.dart';
import '../../../core/widgets/lexivora_button.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/lexivora_progress_indicator.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/state_views.dart';
import '../../../shared/providers/app_providers.dart';
import '../../vocabulary/application/vocabulary_providers.dart';
import '../application/streak_challenge_providers.dart';
import '../domain/learning_journey.dart';
import '../domain/learning_streak_and_challenge.dart';

/// Displays the learner's persistent 30-day vocabulary challenge (10 learned
/// words per day), streak metrics, and day-by-day completion grid.
class ThirtyDayChallengeScreen extends ConsumerWidget {
  const ThirtyDayChallengeScreen({super.key});

  void _handleBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.today);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final challenge = ref.watch(thirtyDayChallengeProvider);
    final streak = ref.watch(effectiveStreakProvider);
    final dailyAsync = ref.watch(dailySessionProvider);
    final now = ref.watch(clockProvider)();
    final todayKey = DateKey.fromLocalDate(now);
    final currentDay = challenge.currentDayNumber(todayDateKey: todayKey);
    final currentWeek = LearningJourney.weekForDay(currentDay);
    final completedToday = challenge.hasCompletedOnDate(todayKey);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => _handleBack(context),
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('30-day challenge'),
      ),
      body: ResponsivePage(
        safeTop: false,
        padding: EdgeInsets.zero,
        child: dailyAsync.when(
          loading: () => const AppLoadingView(message: 'Loading challenge'),
          error: (_, _) => AppErrorView(
            message: 'We could not load today’s learning goal right now.',
            onRetry: () => ref.invalidate(dailySessionProvider),
          ),
          data: (dailySession) => ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageHorizontal,
              AppSpacing.sm,
              AppSpacing.pageHorizontal,
              AppSpacing.xl,
            ),
            children: [
              _ChallengeHeroCard(
                challenge: challenge,
                currentDay: currentDay,
                completedToday: completedToday,
              ),
              const SizedBox(height: AppSpacing.md),
              _StreakSummaryRow(streak: streak),
              const SizedBox(height: AppSpacing.lg),
              _TodayGoalCard(
                completedCount: dailySession.completedCount,
                targetCount: ThirtyDayChallengeState.dailyWordTarget,
                completedToday: completedToday,
                challengeComplete: challenge.isComplete,
                week: currentWeek,
                onOpenToday: () => context.go(AppRoutes.today),
              ),
              if (challenge.isComplete) ...[
                const SizedBox(height: AppSpacing.lg),
                LexivoraCard(
                  backgroundColor: AppColors.primaryTint,
                  borderColor: AppColors.primary,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Challenge complete',
                        style: textTheme.titleMedium?.copyWith(
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'You completed all 30 challenge days by reaching your 10-word daily vocabulary target.',
                        style: textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              const SectionHeader(
                title: '4-week learning journey',
                subtitle: 'Structured focus without resetting your progress',
              ),
              const SizedBox(height: AppSpacing.sm),
              for (final week in LearningJourney.weeks) ...[
                _JourneyWeekCard(
                  week: week,
                  isCurrentWeek:
                      !challenge.isComplete &&
                      week.weekNumber == currentWeek.weekNumber,
                  completedInWeek: challenge.completedDays
                      .where((day) => week.containsDay(day.dayNumber))
                      .length,
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              const SizedBox(height: AppSpacing.lg),
              SectionHeader(
                title: '30-day progress',
                subtitle: challenge.completedCount == 0
                    ? 'Complete today’s 10 words to finish Day 1'
                    : '${challenge.completedCount} completed · ${challenge.remainingDays} remaining',
              ),
              const SizedBox(height: AppSpacing.sm),
              LexivoraCard(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ChallengeDayGrid(
                      challenge: challenge,
                      currentDay: currentDay,
                      completedToday: completedToday,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Missing a calendar day never resets your completed days. Resume at your next open challenge day anytime.',
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChallengeHeroCard extends StatelessWidget {
  const _ChallengeHeroCard({
    required this.challenge,
    required this.currentDay,
    required this.completedToday,
  });

  final ThirtyDayChallengeState challenge;
  final int currentDay;
  final bool completedToday;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final headline = challenge.isComplete
        ? '30 of 30 complete'
        : 'Day $currentDay of ${ThirtyDayChallengeState.totalDays}';
    final statusLine = challenge.isComplete
        ? 'All challenge days finished'
        : completedToday
        ? 'Completed today'
        : '${challenge.remainingDays} days remaining';

    return LexivoraCard(
      backgroundColor: AppColors.primary,
      borderColor: AppColors.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            headline,
            style: textTheme.headlineMedium?.copyWith(color: AppColors.surface),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${challenge.completedCount} completed · $statusLine',
            style: textTheme.bodyMedium?.copyWith(color: AppColors.accent),
          ),
          const SizedBox(height: AppSpacing.md),
          LexivoraProgressBar(
            value: challenge.progress,
            height: 8,
            backgroundColor: AppColors.primaryPressed,
            fillColor: AppColors.accent,
            semanticLabel:
                '30-day challenge progress: ${challenge.completedCount} of ${ThirtyDayChallengeState.totalDays} days completed',
          ),
        ],
      ),
    );
  }
}

class _StreakSummaryRow extends StatelessWidget {
  const _StreakSummaryRow({required this.streak});

  final EffectiveStreak streak;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        Expanded(
          child: LexivoraCard(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Current streak', style: textTheme.bodySmall),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  streak.currentStreak == 1
                      ? '1 day'
                      : '${streak.currentStreak} days',
                  style: textTheme.titleLarge?.copyWith(
                    color: AppColors.primary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: LexivoraCard(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Best streak', style: textTheme.bodySmall),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  streak.bestStreak == 1
                      ? '1 day'
                      : '${streak.bestStreak} days',
                  style: textTheme.titleLarge?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _TodayGoalCard extends StatelessWidget {
  const _TodayGoalCard({
    required this.completedCount,
    required this.targetCount,
    required this.completedToday,
    required this.challengeComplete,
    required this.week,
    required this.onOpenToday,
  });

  final int completedCount;
  final int targetCount;
  final bool completedToday;
  final bool challengeComplete;
  final JourneyWeek week;
  final VoidCallback onOpenToday;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final clampedCompleted = completedCount.clamp(0, targetCount);
    final label = challengeComplete
        ? 'Daily vocabulary target'
        : completedToday
        ? 'Today’s challenge goal complete'
        : 'Today’s challenge goal';
    final copy = challengeComplete
        ? 'Keep learning 10 words a day to maintain your streak.'
        : completedToday
        ? 'You learned $clampedCompleted of $targetCount words today.'
        : 'Learn $targetCount words on Today to complete your next challenge day ($clampedCompleted of $targetCount done).';

    return LexivoraCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(copy, style: textTheme.bodyMedium),
          if (!challengeComplete) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Focus: ${week.dailyObjective}',
              style: textTheme.bodySmall?.copyWith(color: AppColors.primary),
            ),
          ],
          if (!completedToday && !challengeComplete) ...[
            const SizedBox(height: AppSpacing.md),
            LexivoraPrimaryButton(
              label: 'Go to Today',
              icon: Icons.today_outlined,
              onPressed: onOpenToday,
            ),
          ],
        ],
      ),
    );
  }
}

class _JourneyWeekCard extends StatelessWidget {
  const _JourneyWeekCard({
    required this.week,
    required this.isCurrentWeek,
    required this.completedInWeek,
  });

  final JourneyWeek week;
  final bool isCurrentWeek;
  final int completedInWeek;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final totalDaysInWeek = week.endDay - week.startDay + 1;

    return LexivoraCard(
      backgroundColor: isCurrentWeek
          ? AppColors.primaryTint
          : AppColors.surface,
      borderColor: isCurrentWeek ? AppColors.primary : AppColors.border,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(week.title, style: textTheme.titleSmall)),
              Text(
                '$completedInWeek/$totalDaysInWeek',
                style: textTheme.labelSmall?.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(week.focus, style: textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _ChallengeDayGrid extends StatelessWidget {
  const _ChallengeDayGrid({
    required this.challenge,
    required this.currentDay,
    required this.completedToday,
  });

  final ThirtyDayChallengeState challenge;
  final int currentDay;
  final bool completedToday;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final dateFmt = DateFormat('d MMM');

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: ThirtyDayChallengeState.totalDays,
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 64,
        mainAxisSpacing: AppSpacing.sm,
        crossAxisSpacing: AppSpacing.sm,
        childAspectRatio: 0.92,
      ),
      itemBuilder: (context, index) {
        final dayNumber = index + 1;
        final record = challenge.recordForDay(dayNumber);
        final isCompleted = record != null;
        final isCurrent =
            !challenge.isComplete && !completedToday && dayNumber == currentDay;

        final bgColor = isCompleted
            ? AppColors.primary
            : isCurrent
            ? AppColors.primaryTint
            : AppColors.surface;
        final borderColor = isCompleted || isCurrent
            ? AppColors.primary
            : AppColors.border;
        final fgColor = isCompleted
            ? AppColors.surface
            : isCurrent
            ? AppColors.primary
            : AppColors.textPrimary;

        final parsedDate = record == null
            ? null
            : DateKey.tryParseLocalDate(record.completedDateKey);
        final subLabel = parsedDate != null
            ? dateFmt.format(parsedDate)
            : (isCurrent ? 'Today' : '');

        final semanticStatus = isCompleted
            ? 'completed${parsedDate != null ? ' on ${dateFmt.format(parsedDate)}' : ''}'
            : isCurrent
            ? 'current day'
            : 'upcoming';

        return Semantics(
          label: 'Day $dayNumber, $semanticStatus',
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: AppRadii.controlBorder,
              border: Border.all(color: borderColor),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 2,
                vertical: AppSpacing.xs,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$dayNumber',
                          style: textTheme.labelMedium?.copyWith(
                            color: fgColor,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (isCompleted) ...[
                          const SizedBox(width: 2),
                          const Icon(
                            Icons.check_rounded,
                            size: 12,
                            color: AppColors.accent,
                          ),
                        ],
                      ],
                    ),
                    if (subLabel.isNotEmpty)
                      Text(
                        subLabel,
                        maxLines: 1,
                        style: textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          color: isCompleted
                              ? AppColors.accent
                              : AppColors.primary,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
