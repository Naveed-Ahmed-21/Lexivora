import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/widgets/lexivora_button.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/lexivora_progress_indicator.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/application/auth_providers.dart';
import '../../speaking/application/accent_controller.dart';
import '../../vocabulary/application/meaning_language_controller.dart';
import '../application/learning_level_controller.dart';
import '../application/review_providers.dart';
import '../domain/spaced_repetition_scheduler.dart';

/// Third bottom-navigation tab providing real review metrics, learning level
/// selection, and entry to flashcard practice.
class PracticeHomeScreen extends ConsumerWidget {
  const PracticeHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(reviewQueueSummaryProvider);
    final levelState = ref.watch(learningLevelProvider);
    final accentState = ref.watch(accentSelectionProvider).asData?.value;
    final meaningLanguage = ref.watch(meaningLanguageProvider);
    final authState = ref.watch(authControllerProvider);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: ResponsivePage(
        padding: EdgeInsets.zero,
        child: summaryAsync.when(
          loading: () =>
              const AppLoadingView(message: 'Loading practice overview'),
          error: (error, _) {
            final message = error is AppFailure
                ? error.message
                : 'We could not load your practice summary. Please try again.';
            return AppErrorView(
              message: message,
              onRetry: () {
                ref.invalidate(reviewRecordsProvider);
                ref.invalidate(reviewQueueSummaryProvider);
              },
            );
          },
          data: (summary) {
            final totalWords = summary.totalReviewedWords + summary.newCount;
            final progress = totalWords == 0
                ? 0.0
                : (summary.totalReviewedWords / totalWords).clamp(0.0, 1.0);
            final dueNow = summary.overdueCount + summary.dueCount;

            return RefreshIndicator(
              color: AppColors.primary,
              onRefresh: () async {
                ref.invalidate(reviewRecordsProvider);
                await ref.read(reviewQueueSummaryProvider.future);
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pageHorizontal,
                  AppSpacing.lg,
                  AppSpacing.pageHorizontal,
                  AppSpacing.xl,
                ),
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Practice', style: textTheme.headlineMedium),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'Active recall and spaced-repetition reviews.',
                              style: textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Settings',
                        icon: const Icon(
                          Icons.settings_outlined,
                          color: AppColors.textPrimary,
                        ),
                        onPressed: () => context.push(AppRoutes.settings),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  _ReviewSummaryCard(
                    summary: summary,
                    totalWords: totalWords,
                    progress: progress,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  const SectionHeader(title: 'Flashcards'),
                  const SizedBox(height: AppSpacing.sm),
                  LexivoraCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          summary.actionableCount > 0
                              ? 'Review due and new words'
                              : 'All caught up for today',
                          style: textTheme.titleMedium,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          summary.actionableCount > 0
                              ? _buildQueueCopy(
                                  dueNow: dueNow,
                                  newCount: summary.newCount,
                                )
                              : 'Every word in the starter set is scheduled for a future day.',
                          style: textTheme.bodyMedium,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        LexivoraPrimaryButton(
                          label: summary.actionableCount > 0
                              ? 'Start flashcards'
                              : 'No cards due',
                          icon: summary.actionableCount > 0
                              ? Icons.style_outlined
                              : Icons.check_circle_outline_rounded,
                          onPressed: summary.actionableCount > 0
                              ? () => context.push(AppRoutes.flashcards)
                              : null,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  const SectionHeader(title: 'Speaking'),
                  const SizedBox(height: AppSpacing.sm),
                  LexivoraCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Speaking practice', style: textTheme.titleMedium),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Practice words, sentences, and everyday prompts aloud with speech-to-text transcripts.',
                          style: textTheme.bodyMedium,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        LexivoraSecondaryButton(
                          label: 'Open speaking practice',
                          icon: Icons.mic_none_rounded,
                          onPressed: () => context.push(AppRoutes.speaking),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  const SectionHeader(title: 'Quiz'),
                  const SizedBox(height: AppSpacing.sm),
                  LexivoraCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Multiple-choice quiz',
                          style: textTheme.titleMedium,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Test word meanings with instant feedback and answer review.',
                          style: textTheme.bodyMedium,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        LexivoraSecondaryButton(
                          label: 'Start quiz',
                          icon: Icons.quiz_outlined,
                          onPressed: () => context.push(AppRoutes.quiz),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  LexivoraCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Word matching', style: textTheme.titleMedium),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Pair each word with its correct definition.',
                          style: textTheme.bodyMedium,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        LexivoraSecondaryButton(
                          label: 'Start matching',
                          icon: Icons.compare_arrows_rounded,
                          onPressed: () => context.push(AppRoutes.matching),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  LexivoraCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Sentence completion',
                          style: textTheme.titleMedium,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Fill blanks inside verified example sentences.',
                          style: textTheme.bodyMedium,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        LexivoraSecondaryButton(
                          label: 'Start sentences',
                          icon: Icons.short_text_rounded,
                          onPressed: () =>
                              context.push(AppRoutes.sentenceCompletion),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  const SectionHeader(title: 'Progress'),
                  const SizedBox(height: AppSpacing.sm),
                  LexivoraCard(
                    onTap: () => context.push(AppRoutes.progress),
                    padding: const EdgeInsets.all(AppSpacing.md),
                    semanticLabel: 'Progress and history. Tap to view completed sessions and stats.',
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Progress and history',
                                style: textTheme.titleSmall,
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                'Review accuracy, activity, and completed sessions.',
                                style: textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.textMuted,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  const SectionHeader(title: 'Preferences'),
                  const SizedBox(height: AppSpacing.sm),
                  LexivoraCard(
                    onTap: () => context.push(AppRoutes.learningLevel),
                    padding: const EdgeInsets.all(AppSpacing.md),
                    semanticLabel:
                        'Learning level: ${levelState.level.label}. Tap to change.',
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Learning level',
                                style: textTheme.titleSmall,
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                levelState.hasExplicitSelection
                                    ? levelState.level.label
                                    : '${levelState.level.label} (default — tap to choose)',
                                style: textTheme.bodyMedium?.copyWith(
                                  color: AppColors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.textMuted,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  LexivoraCard(
                    onTap: () => context.push(AppRoutes.speakingAccent),
                    padding: const EdgeInsets.all(AppSpacing.md),
                    semanticLabel:
                        'Pronunciation accent: ${accentState?.summaryLabel ?? "Tap to check device voices"}.',
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Pronunciation accent',
                                style: textTheme.titleSmall,
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                accentState?.summaryLabel ??
                                    'Tap to check available device voices',
                                style: textTheme.bodyMedium?.copyWith(
                                  color: AppColors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.textMuted,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  LexivoraCard(
                    onTap: () => context.push(AppRoutes.meaningLanguage),
                    padding: const EdgeInsets.all(AppSpacing.md),
                    semanticLabel:
                        'Meaning language: ${meaningLanguage.englishLabel}. Tap to change.',
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Meaning language',
                                style: textTheme.titleSmall,
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                meaningLanguage.code == 'en'
                                    ? 'English'
                                    : '${meaningLanguage.englishLabel} (${meaningLanguage.nativeLabel})',
                                style: textTheme.bodyMedium?.copyWith(
                                  color: AppColors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.textMuted,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  LexivoraCard(
                    onTap: () => context.push(AppRoutes.placementAssessment),
                    padding: const EdgeInsets.all(AppSpacing.md),
                    semanticLabel: 'Placement check. Take a short vocabulary and optional speaking readiness check.',
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Placement check',
                                style: textTheme.titleSmall,
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                'Check your level with 9 quick vocabulary questions',
                                style: textTheme.bodyMedium?.copyWith(
                                  color: AppColors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.textMuted,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  LexivoraCard(
                    onTap: () => context.push(AppRoutes.account),
                    padding: const EdgeInsets.all(AppSpacing.md),
                    semanticLabel:
                        'Account and cloud sync. ${authState.isSignedIn ? "Signed in as ${authState.user!.email}." : "Guest mode offline-first."} Tap to manage.',
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Account & cloud sync',
                                style: textTheme.titleSmall,
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                authState.isSignedIn
                                    ? authState.user!.email
                                    : 'Guest mode — optional cloud backup',
                                style: textTheme.bodyMedium?.copyWith(
                                  color: AppColors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.textMuted,
                        ),
                      ],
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

  String _buildQueueCopy({required int dueNow, required int newCount}) {
    final parts = <String>[];
    if (dueNow > 0) {
      parts.add(dueNow == 1 ? '1 review due' : '$dueNow reviews due');
    }
    if (newCount > 0) {
      parts.add(newCount == 1 ? '1 new word' : '$newCount new words');
    }
    return '${parts.join(' and ')} ready in your queue.';
  }
}

class _ReviewSummaryCard extends StatelessWidget {
  const _ReviewSummaryCard({
    required this.summary,
    required this.totalWords,
    required this.progress,
  });

  final ReviewQueueSummary summary;
  final int totalWords;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final dueNow = summary.overdueCount + summary.dueCount;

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
              _Metric(label: 'Due now', value: '$dueNow', textTheme: textTheme),
              _Metric(
                label: 'New',
                value: '${summary.newCount}',
                textTheme: textTheme,
              ),
              _Metric(
                label: 'Scheduled',
                value: '${summary.scheduledCount}',
                textTheme: textTheme,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          LexivoraProgressBar(
            value: progress,
            height: 8,
            backgroundColor: AppColors.primaryPressed,
            fillColor: AppColors.accent,
            semanticLabel:
                '${summary.totalReviewedWords} of $totalWords starter words reviewed',
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '${summary.totalReviewedWords} of $totalWords words reviewed at least once',
            style: textTheme.bodySmall?.copyWith(color: AppColors.surface),
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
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
