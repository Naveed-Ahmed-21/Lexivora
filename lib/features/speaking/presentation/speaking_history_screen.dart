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
import '../application/speaking_providers.dart';
import '../domain/speaking_models.dart';

/// Displays all persisted speaking practice attempts ordered newest-first.
class SpeakingHistoryScreen extends ConsumerWidget {
  const SpeakingHistoryScreen({super.key});

  void _handleBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.speaking);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attemptsAsync = ref.watch(speakingAttemptsProvider);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => _handleBack(context),
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('Speaking History'),
      ),
      body: ResponsivePage(
        safeTop: false,
        padding: EdgeInsets.zero,
        child: attemptsAsync.when(
          loading: () =>
              const AppLoadingView(message: 'Loading speaking history'),
          error: (error, _) {
            final message = error is AppFailure
                ? error.message
                : 'We could not load your speaking history.';
            return AppErrorView(
              message: message,
              onRetry: () => ref.invalidate(speakingAttemptsProvider),
            );
          },
          data: (attempts) {
            if (attempts.isEmpty) {
              return AppEmptyView(
                title: 'No speaking history yet',
                message:
                    'Complete a word, sentence, or conversation speaking exercise '
                    'to see your transcripts here.',
                actionLabel: 'Start Speaking Practice',
                onAction: () => context.go(AppRoutes.speaking),
              );
            }

            return RefreshIndicator(
              color: AppColors.primary,
              onRefresh: () async {
                ref.invalidate(speakingAttemptsProvider);
                await ref.read(speakingAttemptsProvider.future);
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pageHorizontal,
                  AppSpacing.sm,
                  AppSpacing.pageHorizontal,
                  AppSpacing.xl,
                ),
                children: [
                  Text(
                    'Transcripts reflect speech recognition output only, not '
                    'pronunciation accuracy scores.',
                    style: textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  ...attempts.map(
                    (attempt) => Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: _HistoryCard(attempt: attempt),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.attempt});

  final SpeakingAttempt attempt;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final dateText = DateFormat('d MMM y · HH:mm').format(attempt.timestamp);
    final isEmptySpeech = attempt.recognizedText.trim().isEmpty;
    final statusColor = isEmptySpeech
        ? AppColors.error
        : attempt.transcriptionMatched == false
        ? AppColors.textSecondary
        : AppColors.primary;

    return LexivoraCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xxs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                attempt.structuredMode?.label ?? attempt.exerciseType.label,
                style: textTheme.labelMedium?.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(attempt.learningLevel.label, style: textTheme.labelSmall),
              Text(dateText, style: textTheme.labelSmall),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            attempt.exerciseTitle ?? attempt.expectedText,
            style: textTheme.titleSmall,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            isEmptySpeech
                ? 'No speech recognized.'
                : 'Transcript: ${attempt.recognizedText}',
            style: textTheme.bodyMedium?.copyWith(
              color: isEmptySpeech
                  ? AppColors.textMuted
                  : AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xxs,
            children: [
              Text(
                attempt.statusLabel,
                style: textTheme.labelSmall?.copyWith(
                  color: statusColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (attempt.wordMatchPercent != null &&
                  attempt.exerciseType != SpeakingExerciseType.conversation)
                Text(
                  '${attempt.wordMatchPercent}% coverage',
                  style: textTheme.labelSmall,
                ),
              if (attempt.durationMs != null && attempt.durationMs! > 0)
                Text(
                  '${(attempt.durationMs! / 1000.0).toStringAsFixed(1)}s',
                  style: textTheme.labelSmall,
                ),
              if (attempt.wordsPerMinute != null && attempt.wordsPerMinute! > 0)
                Text(
                  '${attempt.wordsPerMinute} WPM',
                  style: textTheme.labelSmall,
                ),
              if (attempt.reachedTargetDuration != null &&
                  attempt.targetDurationSeconds != null)
                Text(
                  attempt.reachedTargetDuration!
                      ? '${attempt.targetDurationSeconds}s target reached'
                      : 'Under ${attempt.targetDurationSeconds}s target',
                  style: textTheme.labelSmall,
                ),
              if (attempt.retryCount > 0)
                Text(
                  attempt.retryCount == 1
                      ? '1 retry'
                      : '${attempt.retryCount} retries',
                  style: textTheme.labelSmall,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
