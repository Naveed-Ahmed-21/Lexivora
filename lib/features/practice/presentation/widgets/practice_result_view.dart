import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/widgets/lexivora_button.dart';
import '../../../../core/widgets/lexivora_card.dart';
import '../../domain/quiz_models.dart';

/// Shared completion summary displaying real score, accuracy, save-failure
/// retry, and incorrect-answer review for Phase 03D practice exercises.
class PracticeResultView extends StatelessWidget {
  const PracticeResultView({
    super.key,
    required this.title,
    required this.score,
    required this.total,
    required this.answers,
    required this.isSaved,
    required this.isSubmitting,
    required this.onRetrySave,
    required this.onDone,
    this.errorMessage,
    this.extraNote,
  });

  final String title;
  final int score;
  final int total;
  final List<QuizAnswer> answers;
  final bool isSaved;
  final bool isSubmitting;
  final String? errorMessage;
  final String? extraNote;
  final VoidCallback onRetrySave;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final percent = total == 0 ? 0 : ((score / total) * 100).round();
    final incorrect = answers.where((answer) => !answer.isCorrect).toList();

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
                Text(title, style: textTheme.headlineMedium),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  isSaved
                      ? 'Your result has been saved to this device.'
                      : 'Review your score below.',
                  style: textTheme.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.lg),
                LexivoraCard(
                  backgroundColor: AppColors.primary,
                  borderColor: AppColors.primary,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: AppSpacing.xl,
                        runSpacing: AppSpacing.md,
                        children: [
                          _ResultStat(
                            value: '$score / $total',
                            label: 'First-try score',
                            textTheme: textTheme,
                          ),
                          _ResultStat(
                            value: '$percent%',
                            label: 'Accuracy',
                            textTheme: textTheme,
                          ),
                        ],
                      ),
                      if (extraNote != null) ...[
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          extraNote!,
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.surface,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (errorMessage != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  LexivoraCard(
                    backgroundColor: AppColors.errorTint,
                    borderColor: AppColors.error,
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          errorMessage!,
                          style: textTheme.bodyMedium?.copyWith(
                            color: AppColors.error,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        LexivoraSecondaryButton(
                          label: 'Retry save',
                          onPressed: isSubmitting ? null : onRetrySave,
                          isLoading: isSubmitting,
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
                      : 'Review missed items (${incorrect.length})',
                  style: textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                if (incorrect.isEmpty)
                  LexivoraCard(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    backgroundColor: AppColors.primaryTint,
                    borderColor: AppColors.primary,
                    child: Text(
                      'Every item was answered correctly on the first try.',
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
                              'Correct: ${answer.correctLabel}',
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

class _ResultStat extends StatelessWidget {
  const _ResultStat({
    required this.value,
    required this.label,
    required this.textTheme,
  });

  final String value;
  final String label;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: textTheme.displayMedium?.copyWith(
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
