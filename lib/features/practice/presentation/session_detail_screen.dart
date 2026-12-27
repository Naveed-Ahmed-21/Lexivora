import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/state_views.dart';
import '../application/progress_providers.dart';
import '../domain/progress_aggregator.dart';

/// Displays persisted results and answer-by-answer review for a completed
/// practice session.
class SessionDetailScreen extends ConsumerWidget {
  const SessionDetailScreen({super.key, required this.attemptId});

  final String attemptId;

  void _handleBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.progress);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attemptAsync = ref.watch(attemptByIdProvider(attemptId));
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => _handleBack(context),
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('Session details'),
      ),
      body: ResponsivePage(
        safeTop: false,
        padding: EdgeInsets.zero,
        child: attemptAsync.when(
          loading: () => const AppLoadingView(message: 'Loading session'),
          error: (error, _) => AppErrorView(
            message: error is AppFailure
                ? error.message
                : 'We could not load this session.',
            onRetry: () => ref.invalidate(attemptByIdProvider(attemptId)),
          ),
          data: (attempt) {
            if (attempt == null) {
              return AppEmptyView(
                title: 'Session not found',
                message: 'This practice attempt is no longer available.',
                actionLabel: 'Back to Progress',
                onAction: () => _handleBack(context),
              );
            }

            final type = PracticeActivityType.fromQuizId(attempt.quizId);
            final timestamp = DateFormat('EEEE, d MMM y · HH:mm')
                .format(attempt.completedAt);
            final incorrectCount = attempt.incorrectAnswers.length;

            return ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageHorizontal,
                AppSpacing.sm,
                AppSpacing.pageHorizontal,
                AppSpacing.xl,
              ),
              children: [
                Text(type.label, style: textTheme.headlineSmall),
                const SizedBox(height: AppSpacing.xxs),
                Text(timestamp, style: textTheme.bodySmall),
                const SizedBox(height: AppSpacing.md),
                LexivoraCard(
                  backgroundColor: AppColors.primary,
                  borderColor: AppColors.primary,
                  child: Wrap(
                    spacing: AppSpacing.xl,
                    runSpacing: AppSpacing.md,
                    children: [
                      _DetailMetric(
                        label: 'Score',
                        value: '${attempt.score} / ${attempt.totalQuestions}',
                        textTheme: textTheme,
                      ),
                      _DetailMetric(
                        label: 'Accuracy',
                        value: '${attempt.accuracyPercent}%',
                        textTheme: textTheme,
                      ),
                      _DetailMetric(
                        label: 'Incorrect',
                        value: '$incorrectCount',
                        textTheme: textTheme,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text('Answers', style: textTheme.titleMedium),
                const SizedBox(height: AppSpacing.sm),
                ...attempt.answers.map(
                  (answer) => Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: LexivoraCard(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      backgroundColor: answer.isCorrect
                          ? AppColors.surface
                          : AppColors.errorTint,
                      borderColor: answer.isCorrect
                          ? AppColors.border
                          : AppColors.error,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  answer.word,
                                  style: textTheme.titleSmall,
                                ),
                              ),
                              Icon(
                                answer.isCorrect
                                    ? Icons.check_circle_rounded
                                    : Icons.cancel_rounded,
                                size: 18,
                                color: answer.isCorrect
                                    ? AppColors.primary
                                    : AppColors.error,
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Your answer: ${answer.selectedLabel}',
                            style: textTheme.bodySmall?.copyWith(
                              color: answer.isCorrect
                                  ? AppColors.textSecondary
                                  : AppColors.error,
                            ),
                          ),
                          if (!answer.isCorrect) ...[
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'Correct: ${answer.correctLabel}',
                              style: textTheme.bodyMedium?.copyWith(
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DetailMetric extends StatelessWidget {
  const _DetailMetric({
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
