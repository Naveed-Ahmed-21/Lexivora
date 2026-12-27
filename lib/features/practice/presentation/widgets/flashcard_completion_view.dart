import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/widgets/lexivora_button.dart';
import '../../../../core/widgets/lexivora_card.dart';
import '../../application/flashcard_session_controller.dart';
import '../../domain/review_record.dart';

/// Displays real results after completing a flashcard session.
class FlashcardCompletionView extends StatelessWidget {
  const FlashcardCompletionView({
    super.key,
    required this.session,
    required this.now,
    required this.onDone,
  });

  final FlashcardSessionState session;
  final DateTime now;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final dueAgainToday = session.dueAgainTodayCount(now);
    final earliestFuture = session.earliestFutureReviewDate(now);

    final nextReviewText = earliestFuture != null
        ? 'Earliest next review: ${DateFormat('EEEE, d MMM').format(earliestFuture)}'
        : dueAgainToday > 0
        ? 'All reviewed cards are scheduled again for today.'
        : 'Reviews saved.';

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageHorizontal,
              AppSpacing.lg,
              AppSpacing.pageHorizontal,
              AppSpacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(
                    color: AppColors.primaryTint,
                    borderRadius: AppRadii.cardBorder,
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    size: 28,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text('Session complete', style: textTheme.headlineMedium),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  session.reviewedCount == 1
                      ? 'You reviewed 1 word. Your schedule is updated.'
                      : 'You reviewed ${session.reviewedCount} words. Your schedule is updated.',
                  style: textTheme.bodyLarge?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                LexivoraCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Rating breakdown', style: textTheme.titleSmall),
                      const SizedBox(height: AppSpacing.md),
                      const Divider(),
                      const SizedBox(height: AppSpacing.md),
                      for (final rating in ReviewRating.values) ...[
                        _BreakdownRow(
                          label: rating.label,
                          count: session.countForRating(rating),
                        ),
                        if (rating != ReviewRating.easy)
                          const SizedBox(height: AppSpacing.sm),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                LexivoraCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  backgroundColor: AppColors.surfaceMuted,
                  borderColor: AppColors.border,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Next review', style: textTheme.titleSmall),
                      const SizedBox(height: AppSpacing.xs),
                      Text(nextReviewText, style: textTheme.bodyMedium),
                      if (dueAgainToday > 0 && earliestFuture != null) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          dueAgainToday == 1
                              ? '1 word rated Again is due again today.'
                              : '$dueAgainToday words rated Again are due again today.',
                          style: textTheme.bodySmall,
                        ),
                      ],
                    ],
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

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(child: Text(label, style: textTheme.bodyMedium)),
        const SizedBox(width: AppSpacing.md),
        Text(
          '$count',
          style: textTheme.titleSmall?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
