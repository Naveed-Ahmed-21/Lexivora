import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/lexivora_button.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/lexivora_progress_indicator.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/state_views.dart';
import '../../vocabulary/application/meaning_language_controller.dart';
import '../../vocabulary/application/vocabulary_providers.dart';
import '../../vocabulary/domain/vocabulary_word.dart';
import '../../vocabulary/presentation/widgets/localized_meaning_block.dart';
import '../application/learning_level_controller.dart';
import '../application/sentence_completion_providers.dart';
import '../domain/quiz_models.dart';
import 'widgets/practice_result_view.dart';

/// Interactive fill-in-the-blank screen using only verified example sentences.
class SentenceCompletionScreen extends ConsumerStatefulWidget {
  const SentenceCompletionScreen({super.key});

  @override
  ConsumerState<SentenceCompletionScreen> createState() =>
      _SentenceCompletionScreenState();
}

class _SentenceCompletionScreenState
    extends ConsumerState<SentenceCompletionScreen> {
  bool _initialized = false;

  void _handleBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.practice);
    }
  }

  void _initializeIfNeeded(List<VocabularyWord> words) {
    if (_initialized) return;
    _initialized = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final level = ref.read(learningLevelProvider).level;
        ref
            .read(sentenceCompletionSessionProvider.notifier)
            .startSession(words: words, preferredLevel: level);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final wordsAsync = ref.watch(allPublishedWordsProvider);
    final session = ref.watch(sentenceCompletionSessionProvider);
    final meaningLanguage = ref.watch(meaningLanguageProvider);
    final controller = ref.read(sentenceCompletionSessionProvider.notifier);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => _handleBack(context),
          tooltip: 'Close sentence completion',
          icon: const Icon(Icons.close_rounded),
        ),
        title: const Text('Sentence completion'),
      ),
      body: ResponsivePage(
        safeTop: false,
        padding: EdgeInsets.zero,
        child: wordsAsync.when(
          loading: () => const AppLoadingView(message: 'Preparing sentences'),
          error: (_, _) => AppErrorView(
            message: 'We could not load vocabulary examples right now.',
            onRetry: () {
              _initialized = false;
              ref.invalidate(allPublishedWordsProvider);
            },
          ),
          data: (words) {
            if (!_initialized) {
              _initializeIfNeeded(words);
              return const AppLoadingView(message: 'Preparing sentences');
            }

            if (session.totalQuestions == 0) {
              return AppEmptyView(
                icon: Icons.short_text_rounded,
                title: 'Not enough example sentences',
                message: 'No verified sentences could be masked unambiguously with enough word choices.',
                actionLabel: 'Back to Practice',
                onAction: () => _handleBack(context),
              );
            }

            if (session.isComplete) {
              return PracticeResultView(
                title: 'Practice complete',
                score: session.score,
                total: session.totalQuestions,
                answers: session.answers,
                isSaved: session.savedAttempt != null,
                isSubmitting: session.isSubmitting,
                errorMessage: session.errorMessage,
                onRetrySave: controller.retryPersist,
                onDone: () => _handleBack(context),
              );
            }

            final question = session.currentQuestion!;
            final submitted = session.currentAnswer;

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.pageHorizontal,
                    AppSpacing.xs,
                    AppSpacing.pageHorizontal,
                    AppSpacing.sm,
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              'Sentence ${session.currentIndex + 1} of ${session.totalQuestions}',
                              style: textTheme.bodySmall,
                            ),
                          ),
                          Text(
                            'Score ${session.score}',
                            style: textTheme.bodySmall?.copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      LexivoraProgressBar(
                        value: session.progress,
                        semanticLabel:
                            'Sentence completion progress: ${session.answers.length} of ${session.totalQuestions} answered',
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.pageHorizontal,
                      AppSpacing.sm,
                      AppSpacing.pageHorizontal,
                      AppSpacing.md,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LexivoraCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Choose the word that completes the sentence (${question.word.partOfSpeech})',
                                style: textTheme.labelSmall?.copyWith(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                submitted == null
                                    ? question.maskedSentence
                                    : question.originalSentence,
                                style: textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w500,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        ...question.options.map(
                          (option) => Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.sm,
                            ),
                            child: _SentenceOptionCard(
                              option: option,
                              correctOptionId: question.correctOptionId,
                              submitted: submitted,
                              onTap: submitted == null
                                  ? () => controller.submitAnswer(option.id)
                                  : null,
                            ),
                          ),
                        ),
                        if (submitted != null) ...[
                          const SizedBox(height: AppSpacing.sm),
                          LexivoraCard(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            backgroundColor: submitted.isCorrect
                                ? AppColors.primaryTint
                                : AppColors.errorTint,
                            borderColor: submitted.isCorrect
                                ? AppColors.primary
                                : AppColors.error,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  submitted.isCorrect ? 'Correct' : 'Incorrect',
                                  style: textTheme.titleSmall?.copyWith(
                                    color: submitted.isCorrect
                                        ? AppColors.primary
                                        : AppColors.error,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.xs),
                                Text(
                                  submitted.explanation,
                                  style: textTheme.bodyMedium?.copyWith(
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                LocalizedMeaningBlock(
                                  word: question.word,
                                  language: meaningLanguage,
                                ),
                              ],
                            ),
                          ),
                        ],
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
                    label: session.isLastQuestion
                        ? 'Finish practice'
                        : 'Next sentence',
                    isLoading: session.isSubmitting,
                    onPressed: submitted != null && !session.isSubmitting
                        ? controller.advanceOrFinish
                        : null,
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

class _SentenceOptionCard extends StatelessWidget {
  const _SentenceOptionCard({
    required this.option,
    required this.correctOptionId,
    required this.submitted,
    required this.onTap,
  });

  final QuizOption option;
  final String correctOptionId;
  final QuizAnswer? submitted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final isAnswered = submitted != null;
    final isSelected = submitted?.selectedOptionId == option.id;
    final isCorrectOption = option.id == correctOptionId;

    var bg = AppColors.surface;
    var border = AppColors.border;
    IconData? trailingIcon;
    Color iconColor = AppColors.textMuted;

    if (isAnswered) {
      if (isCorrectOption) {
        bg = AppColors.primaryTint;
        border = AppColors.primary;
        trailingIcon = Icons.check_circle_rounded;
        iconColor = AppColors.primary;
      } else if (isSelected) {
        bg = AppColors.errorTint;
        border = AppColors.error;
        trailingIcon = Icons.cancel_rounded;
        iconColor = AppColors.error;
      }
    }

    return LexivoraCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      backgroundColor: bg,
      borderColor: border,
      semanticLabel:
          'Option ${option.id.toUpperCase()}: ${option.label}${isAnswered && isCorrectOption ? ', correct answer' : ''}${isAnswered && isSelected && !isCorrectOption ? ', your incorrect choice' : ''}',
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.surfaceMuted,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              option.id.toUpperCase(),
              style: textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              option.label,
              style: textTheme.titleSmall?.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
          ),
          if (trailingIcon != null) ...[
            const SizedBox(width: AppSpacing.sm),
            Icon(trailingIcon, size: 20, color: iconColor),
          ],
        ],
      ),
    );
  }
}
