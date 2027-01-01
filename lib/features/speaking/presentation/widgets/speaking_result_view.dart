import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/widgets/lexivora_button.dart';
import '../../../../core/widgets/lexivora_card.dart';
import '../../../../core/widgets/lexivora_progress_indicator.dart';
import '../../../ai_backend/presentation/widgets/ai_feedback_section.dart';
import '../../application/speaking_session_controller.dart';
import '../../domain/speaking_feedback.dart';
import '../../domain/speaking_models.dart';
import '../../domain/structured_speaking_mode.dart';

/// Displays an honest speech-to-text comparison result with word-level
/// alignment, active listening duration / pace, actionable suggestions, retry,
/// and continue actions. Never presents fabricated pronunciation or phoneme
/// scores.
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
    final feedback = state.feedback;
    final pace = feedback?.pace;
    final aligned = feedback?.comparison;
    final isSentence = exercise.type == SpeakingExerciseType.sentenceSpeaking;
    final isConversation = exercise.type == SpeakingExerciseType.conversation;
    final showMatchPercent =
        !isConversation &&
        feedback != null &&
        feedback.sufficientForComparison &&
        feedback.wordMatchPercent != null;
    final showWordAlignment =
        isSentence && aligned != null && aligned.wordFeedback.isNotEmpty;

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
              if (exercise.title.trim().isNotEmpty &&
                  exercise.title.trim().toLowerCase() !=
                      exercise.targetText.trim().toLowerCase()) ...[
                Text(
                  exercise.title,
                  style: textTheme.labelSmall?.copyWith(
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
              ],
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
              Text(
                feedback?.summary ?? comparison.explanation,
                style: textTheme.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                switch (comparison.status) {
                  TranscriptionComparisonStatus.matched ||
                  TranscriptionComparisonStatus.openEnded => 'When saved, this item will be deferred from immediate repeat.',
                  TranscriptionComparisonStatus.differs =>
                    'When saved, this item will return later for revision.',
                  TranscriptionComparisonStatus.empty =>
                    'Not marked complete yet — retry when you are ready.',
                },
                style: textTheme.bodySmall?.copyWith(
                  color:
                      comparison.status == TranscriptionComparisonStatus.differs
                      ? AppColors.primary
                      : AppColors.textMuted,
                ),
              ),
              if (showMatchPercent) ...[
                const SizedBox(height: AppSpacing.md),
                _CoverageMeter(percent: feedback.wordMatchPercent!),
              ],
              if (pace != null) ...[
                const SizedBox(height: AppSpacing.md),
                _PaceMetricsRow(pace: pace),
              ],
              if (exercise.structuredMode ==
                      StructuredSpeakingMode.oneMinuteSpeaking &&
                  exercise.targetDurationSeconds != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  state.targetReached
                      ? '${exercise.targetDurationSeconds}s active listening target reached (does not verify continuous speech).'
                      : 'Stopped before the ${exercise.targetDurationSeconds}s active listening target.',
                  style: textTheme.bodySmall?.copyWith(
                    color: state.targetReached
                        ? AppColors.primary
                        : AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              const Divider(),
              const SizedBox(height: AppSpacing.md),
              Text(
                isConversation ? 'Prompt' : 'Expected text',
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
              if (showWordAlignment) ...[
                const SizedBox(height: AppSpacing.md),
                _WordAlignmentSection(comparison: aligned),
              ],
              if (state.usedPartialFallback &&
                  state.finalTranscription.trim().isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Recovered from live transcript because no final recognition '
                  'result was returned.',
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textMuted,
                  ),
                ),
              ],
              if (isConversation &&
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
              if (feedback != null && feedback.suggestions.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                const Divider(),
                const SizedBox(height: AppSpacing.sm),
                Text('Suggestions', style: textTheme.titleSmall),
                const SizedBox(height: AppSpacing.xs),
                for (final tip in feedback.suggestions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xxs + 2),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 2),
                          child: Icon(
                            Icons.arrow_right_rounded,
                            size: 16,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xxs),
                        Expanded(child: Text(tip, style: textTheme.bodySmall)),
                      ],
                    ),
                  ),
              ],
              const SizedBox(height: AppSpacing.sm),
              Text(
                feedback?.limitationNote ??
                    SpeakingFeedbackEvaluator.defaultLimitationNote,
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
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
        if (exercise.type != SpeakingExerciseType.wordPronunciation &&
            state.finalTranscription.trim().isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          AiFeedbackSection(
            attemptId:
                '${exercise.id}_${state.finalTranscription.trim().hashCode}',
            mode: exercise.structuredMode?.key ?? exercise.type.key,
            promptText: exercise.targetText,
            transcript: state.finalTranscription.trim(),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        if (comparison.status == TranscriptionComparisonStatus.empty &&
            state.saveErrorMessage == null) ...[
          LexivoraPrimaryButton(
            label: 'Retry speaking',
            icon: Icons.refresh_rounded,
            onPressed: state.isSaving ? null : onRetry,
          ),
          const SizedBox(height: AppSpacing.sm),
          LexivoraSecondaryButton(
            label: state.isLastExercise ? 'Finish session' : 'Continue',
            icon: state.isLastExercise
                ? Icons.check_rounded
                : Icons.arrow_forward_rounded,
            onPressed: state.isSaving ? null : onContinue,
          ),
        ] else ...[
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
      ],
    );
  }
}

class _CoverageMeter extends StatelessWidget {
  const _CoverageMeter({required this.percent});

  final int percent;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final ratio = (percent / 100.0).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xxs,
          children: [
            Text(
              'Recognized-word coverage',
              style: textTheme.labelSmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            Text(
              '$percent%',
              style: textTheme.titleSmall?.copyWith(
                color: AppColors.primary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        LexivoraProgressBar(
          value: ratio,
          height: 6,
          fillColor: AppColors.primary,
          semanticLabel: 'Recognized-word coverage: $percent percent',
        ),
      ],
    );
  }
}

class _PaceMetricsRow extends StatelessWidget {
  const _PaceMetricsRow({required this.pace});

  final SpeakingPace pace;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final band = pace.paceBand;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.sm + 2),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: AppRadii.controlBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.xs,
            children: [
              _PaceStat(
                label: 'Listening time',
                value: pace.formattedDuration,
                textTheme: textTheme,
              ),
              _PaceStat(
                label: 'Words heard',
                value: '${pace.recognizedWordCount}',
                textTheme: textTheme,
              ),
              if (pace.wordsPerMinute != null)
                _PaceStat(
                  label: 'Pace (approx.)',
                  value: '${pace.wordsPerMinute} WPM',
                  textTheme: textTheme,
                ),
            ],
          ),
          if (band != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              '${band.label} — ${band.guidance}',
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.xxs),
          Text(
            pace.wordsPerMinute != null
                ? 'Calculated from recognized words and active listening duration. '
                      'Word stress and intonation are not measured.'
                : 'Measured from active listening start to stop. '
                      'Very short recordings are not rated for pace.',
            style: textTheme.labelSmall?.copyWith(color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

class _PaceStat extends StatelessWidget {
  const _PaceStat({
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
        Text(label, style: textTheme.labelSmall),
        Text(
          value,
          style: textTheme.titleSmall?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _WordAlignmentSection extends StatelessWidget {
  const _WordAlignmentSection({required this.comparison});

  final TranscriptComparison comparison;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Word-by-word comparison',
          style: textTheme.labelSmall?.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: comparison.wordFeedback
              .map((entry) => _WordTokenChip(entry: entry))
              .toList(),
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.xxs,
          children: [
            _LegendLabel(
              text: 'Matched (${comparison.correctCount})',
              icon: Icons.check_rounded,
              color: AppColors.primary,
            ),
            if (comparison.missingCount > 0)
              _LegendLabel(
                text: 'Missing (${comparison.missingCount})',
                icon: Icons.remove_circle_outline_rounded,
                color: AppColors.textSecondary,
              ),
            if (comparison.substitutedCount > 0)
              _LegendLabel(
                text: 'Substituted (${comparison.substitutedCount})',
                icon: Icons.swap_horiz_rounded,
                color: AppColors.error,
              ),
            if (comparison.extraCount > 0)
              _LegendLabel(
                text: 'Extra (${comparison.extraCount})',
                icon: Icons.add_circle_outline_rounded,
                color: AppColors.textMuted,
              ),
          ],
        ),
      ],
    );
  }
}

class _WordTokenChip extends StatelessWidget {
  const _WordTokenChip({required this.entry});

  final WordFeedback entry;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final (bg, border, fg, icon, text) = switch (entry.kind) {
      WordAlignmentKind.matched => (
        AppColors.primaryTint,
        AppColors.primary,
        AppColors.primary,
        Icons.check_rounded,
        entry.expectedWord ?? '',
      ),
      WordAlignmentKind.missing => (
        AppColors.surface,
        AppColors.textMuted,
        AppColors.textSecondary,
        Icons.remove_circle_outline_rounded,
        'missing: ${entry.expectedWord ?? ''}',
      ),
      WordAlignmentKind.substituted => (
        AppColors.errorTint,
        AppColors.error,
        AppColors.error,
        Icons.swap_horiz_rounded,
        '${entry.expectedWord ?? ''} → ${entry.recognizedWord ?? ''}',
      ),
      WordAlignmentKind.extra => (
        AppColors.surfaceMuted,
        AppColors.border,
        AppColors.textSecondary,
        Icons.add_circle_outline_rounded,
        '+${entry.recognizedWord ?? ''}',
      ),
    };

    return Semantics(
      label: entry.semanticDescription,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xxs + 2,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: AppRadii.controlBorder,
          border: Border.all(color: border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: AppSpacing.xxs),
            Flexible(
              child: Text(
                text,
                style: textTheme.labelMedium?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendLabel extends StatelessWidget {
  const _LegendLabel({
    required this.text,
    required this.icon,
    required this.color,
  });

  final String text;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 3),
        Text(
          text,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
        ),
      ],
    );
  }
}
