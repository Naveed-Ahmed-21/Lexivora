import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/widgets/lexivora_button.dart';
import '../../../../core/widgets/lexivora_card.dart';
import '../../application/speaking_session_controller.dart';
import '../../domain/speaking_models.dart';

/// Displays the honest summary of a completed speaking session.
class SpeakingCompletionView extends StatelessWidget {
  const SpeakingCompletionView({
    super.key,
    required this.state,
    required this.onPracticeAgain,
    required this.onViewHistory,
    required this.onBackHome,
    this.isRestarting = false,
  });

  final SpeakingSessionState state;
  final VoidCallback onPracticeAgain;
  final VoidCallback onViewHistory;
  final VoidCallback onBackHome;
  final bool isRestarting;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final total = state.sessionAttempts.length;
    final isConversation =
        state.exerciseType == SpeakingExerciseType.conversation;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LexivoraCard(
          backgroundColor: AppColors.primary,
          borderColor: AppColors.primary,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.check_circle_outline_rounded,
                size: 32,
                color: AppColors.accent,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Session complete',
                style: textTheme.headlineMedium?.copyWith(
                  color: AppColors.surface,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                total == 1
                    ? '1 ${state.exerciseType.label.toLowerCase()} exercise saved.'
                    : '$total ${state.exerciseType.label.toLowerCase()} exercises saved.',
                style: textTheme.bodyMedium?.copyWith(color: AppColors.accent),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        LexivoraCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Transcript summary', style: textTheme.titleSmall),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.lg,
                runSpacing: AppSpacing.md,
                children: [
                  _SummaryMetric(
                    label: 'Completed',
                    value: '$total',
                    textTheme: textTheme,
                  ),
                  if (isConversation)
                    _SummaryMetric(
                      label: 'Transcribed',
                      value: '${state.openEndedCount}',
                      textTheme: textTheme,
                    )
                  else ...[
                    _SummaryMetric(
                      label: 'Matched',
                      value: '${state.matchedCount}',
                      textTheme: textTheme,
                    ),
                    _SummaryMetric(
                      label: 'Differs',
                      value: '${state.differsCount}',
                      textTheme: textTheme,
                    ),
                  ],
                  if (state.emptyCount > 0)
                    _SummaryMetric(
                      label: 'Not recognized',
                      value: '${state.emptyCount}',
                      textTheme: textTheme,
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Results reflect speech-to-text transcription only, not '
                'pronunciation, accent, or fluency scores.',
                style: textTheme.bodySmall,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        LexivoraPrimaryButton(
          label: 'Practice again',
          icon: Icons.mic_none_rounded,
          isLoading: isRestarting,
          onPressed: isRestarting ? null : onPracticeAgain,
        ),
        const SizedBox(height: AppSpacing.sm),
        LexivoraSecondaryButton(
          label: 'View speaking history',
          icon: Icons.history_rounded,
          onPressed: onViewHistory,
        ),
        const SizedBox(height: AppSpacing.sm),
        TextButton(
          onPressed: onBackHome,
          child: const Text('Back to Speaking Practice'),
        ),
      ],
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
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
          style: textTheme.headlineSmall?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(label, style: textTheme.bodySmall),
      ],
    );
  }
}
