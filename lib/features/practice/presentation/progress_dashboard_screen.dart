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
import '../application/learning_level_controller.dart';
import '../application/progress_providers.dart';
import '../application/quiz_providers.dart';
import '../application/review_providers.dart';
import '../../speaking/application/speaking_providers.dart';
import '../../speaking/domain/speaking_models.dart';
import '../domain/progress_aggregator.dart';
import '../domain/quiz_models.dart';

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
