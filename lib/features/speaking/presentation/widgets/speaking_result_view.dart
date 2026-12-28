import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/widgets/lexivora_button.dart';
import '../../../../core/widgets/lexivora_card.dart';
import '../../application/speaking_session_controller.dart';
import '../../domain/speaking_models.dart';

/// Displays an honest speech-to-text comparison result with retry and continue
/// actions. Never presents fabricated pronunciation or phoneme scores.
class SpeakingResultView extends StatelessWidget {
  const SpeakingResultView({
    super.key,
    required this.state,
    required this.exercise,
    required this.comparison,
    required this.onRetry,
    required this.onContinue,
  });

  final SpeakingSessionState state;
  final SpeakingExercise exercise;
  final TranscriptionComparisonResult comparison;
  final VoidCallback onRetry;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final (badgeBg, badgeFg, icon) = switch (comparison.status) {
      TranscriptionComparisonStatus.matched => (
        AppColors.primaryTint,
        AppColors.primary,
        Icons.check_circle_outline_rounded,
      ),
      TranscriptionComparisonStatus.differs => (
        AppColors.surfaceMuted,
        AppColors.textPrimary,
        Icons.compare_arrows_rounded,
      ),
      TranscriptionComparisonStatus.empty => (
        AppColors.errorTint,
        AppColors.error,
        Icons.mic_off_outlined,
      ),
      TranscriptionComparisonStatus.openEnded => (
        AppColors.primaryTint,
        AppColors.primary,
        Icons.forum_outlined,
      ),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LexivoraCard(
          backgroundColor: AppColors.surface,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm + 4,
                  vertical: AppSpacing.xs + 2,
                ),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: AppRadii.pillBorder,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 18, color: badgeFg),
                    const SizedBox(width: AppSpacing.xs + 2),
                    Flexible(
                      child: Text(
                        comparison.headline,
                        style: textTheme.labelMedium?.copyWith(
                          color: badgeFg,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(comparison.explanation, style: textTheme.bodyMedium),
              const SizedBox(height: AppSpacing.md),
              const Divider(),
              const SizedBox(height: AppSpacing.md),
              Text(
                exercise.type == SpeakingExerciseType.conversation
                    ? 'Prompt'
                    : 'Expected text',
                style: textTheme.labelSmall?.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(exercise.targetText, style: textTheme.titleSmall),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Recognized transcript',
                style: textTheme.labelSmall?.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.sm + 4),
                decoration: BoxDecoration(
                  color: AppColors.surfaceMuted,
                  borderRadius: AppRadii.controlBorder,
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  state.finalTranscription.trim().isEmpty
                      ? 'No speech recognized.'
                      : state.finalTranscription.trim(),
                  style: textTheme.bodyLarge?.copyWith(
                    color: state.finalTranscription.trim().isEmpty
                        ? AppColors.textMuted
                        : AppColors.textPrimary,
                  ),
                ),
              ),
              if (exercise.type == SpeakingExerciseType.conversation &&
                  exercise.sampleResponse != null &&
                  exercise.sampleResponse!.trim().isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Sample response (for reference only)',
                  style: textTheme.labelSmall?.copyWith(
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(exercise.sampleResponse!, style: textTheme.bodyMedium),
              ],
              if (state.retryCount > 0) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  state.retryCount == 1
                      ? 'Retry 1'
                      : 'Retries: ${state.retryCount}',
                  style: textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
        if (state.saveErrorMessage != null) ...[
          const SizedBox(height: AppSpacing.md),
          LexivoraCard(
            backgroundColor: AppColors.errorTint,
            borderColor: AppColors.error,
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 20,
                  color: AppColors.error,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    state.saveErrorMessage!,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.error,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        LexivoraPrimaryButton(
          label: state.saveErrorMessage != null
              ? 'Retry saving'
              : state.isLastExercise
              ? 'Finish session'
              : 'Continue',
          isLoading: state.isSaving,
          icon: state.isLastExercise
              ? Icons.check_rounded
              : Icons.arrow_forward_rounded,
          onPressed: state.isSaving ? null : onContinue,
        ),
        const SizedBox(height: AppSpacing.sm),
        LexivoraSecondaryButton(
          label: 'Retry speaking',
          icon: Icons.refresh_rounded,
          onPressed: state.isSaving ? null : onRetry,
        ),
      ],
    );
  }
}
