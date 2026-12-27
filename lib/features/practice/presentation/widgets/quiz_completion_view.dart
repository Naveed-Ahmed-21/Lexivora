import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/widgets/lexivora_button.dart';
import '../../../../core/widgets/lexivora_card.dart';
import '../../application/quiz_providers.dart';

/// Displays real score, accuracy, and incorrect-answer review after a quiz.
class QuizCompletionView extends StatelessWidget {
  const QuizCompletionView({
    super.key,
    required this.session,
    required this.onRetrySave,
    required this.onDone,
  });

  final QuizSessionState session;
  final VoidCallback onRetrySave;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final total = session.totalQuestions;
    final score = session.score;
    final percent = total == 0 ? 0 : ((score / total) * 100).round();
    final incorrect = session.answers
        .where((answer) => !answer.isCorrect)
        .toList();

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageHorizontal,
              AppSpacing.md,
              AppSpacing.pageHorizontal,
              AppSpacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Quiz complete', style: textTheme.headlineMedium),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  session.savedAttempt != null
                      ? 'Your result has been saved to this device.'
                      : 'Review your score below.',
                  style: textTheme.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.lg),
                LexivoraCard(
                  backgroundColor: AppColors.primary,
                  borderColor: AppColors.primary,
                  child: Wrap(
                    spacing: AppSpacing.xl,
                    runSpacing: AppSpacing.md,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$score / $total',
                            style: textTheme.displayMedium?.copyWith(
                              color: AppColors.surface,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          Text(
                            'Score',
                            style: textTheme.bodySmall?.copyWith(
                              color: AppColors.accent,
                            ),
                          ),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$percent%',
                            style: textTheme.displayMedium?.copyWith(
                              color: AppColors.surface,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          Text(
                            'Accuracy',
                            style: textTheme.bodySmall?.copyWith(
                              color: AppColors.accent,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (session.errorMessage != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  LexivoraCard(
                    backgroundColor: AppColors.errorTint,
                    borderColor: AppColors.error,
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          session.errorMessage!,
                          style: textTheme.bodyMedium?.copyWith(
                            color: AppColors.error,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        LexivoraSecondaryButton(
                          label: 'Retry save',
                          onPressed: session.isSubmitting ? null : onRetrySave,
                          isLoading: session.isSubmitting,
                          expand: false,
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                Text(
                  incorrect.isEmpty
                      ? 'All correct'
                      : 'Review incorrect answers (${incorrect.length})',
                  style: textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                if (incorrect.isEmpty)
                  LexivoraCard(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    backgroundColor: AppColors.primaryTint,
                    borderColor: AppColors.primary,
                    child: Text(
                      'Every question was answered correctly.',
                      style: textTheme.bodyMedium?.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                  )
                else
                  ...incorrect.map(
                    (answer) => Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: LexivoraCard(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(answer.word, style: textTheme.titleSmall),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'Your answer: ${answer.selectedLabel}',
                              style: textTheme.bodySmall?.copyWith(
                                color: AppColors.error,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'Correct meaning: ${answer.correctLabel}',
                              style: textTheme.bodyMedium?.copyWith(
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageHorizontal,
            AppSpacing.md,
            AppSpacing.pageHorizontal,
            AppSpacing.md,
          ),
          child: LexivoraPrimaryButton(
            label: 'Back to Practice',
            onPressed: onDone,
          ),
        ),
      ],
    );
  }
}
