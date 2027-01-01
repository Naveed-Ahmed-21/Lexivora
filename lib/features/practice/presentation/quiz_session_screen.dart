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
import '../../vocabulary/presentation/widgets/audio_playback_button.dart';
import '../../vocabulary/presentation/widgets/localized_meaning_block.dart';
import '../../vocabulary/presentation/widgets/pronunciation_display.dart';
import '../application/learning_level_controller.dart';
import '../application/quiz_providers.dart';
import '../domain/quiz_models.dart';
import 'widgets/quiz_completion_view.dart';

/// Interactive word-to-meaning multiple-choice quiz session screen.
class QuizSessionScreen extends ConsumerStatefulWidget {
  const QuizSessionScreen({super.key});

  @override
  ConsumerState<QuizSessionScreen> createState() => _QuizSessionScreenState();
}

class _QuizSessionScreenState extends ConsumerState<QuizSessionScreen> {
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
            .read(quizSessionProvider.notifier)
            .startQuiz(words: words, preferredLevel: level);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final wordsAsync = ref.watch(allPublishedWordsProvider);
    final session = ref.watch(quizSessionProvider);
    final meaningLanguage = ref.watch(meaningLanguageProvider);
    final controller = ref.read(quizSessionProvider.notifier);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => _handleBack(context),
          tooltip: 'Close quiz',
          icon: const Icon(Icons.close_rounded),
        ),
        title: const Text('Multiple-choice quiz'),
      ),
      body: ResponsivePage(
        safeTop: false,
        padding: EdgeInsets.zero,
        child: wordsAsync.when(
          loading: () => const AppLoadingView(message: 'Preparing quiz'),
          error: (_, _) => AppErrorView(
            message: 'We could not load vocabulary for this quiz.',
            onRetry: () {
              _initialized = false;
              ref.invalidate(allPublishedWordsProvider);
            },
          ),
          data: (words) {
            if (!_initialized) {
              _initializeIfNeeded(words);
              return const AppLoadingView(message: 'Preparing quiz');
            }

            if (session.totalQuestions == 0) {
              return AppEmptyView(
                icon: Icons.quiz_outlined,
                title: 'Not enough words for a quiz',
                message: 'A multiple-choice quiz needs at least four words with distinct definitions.',
                actionLabel: 'Back to Practice',
                onAction: () => _handleBack(context),
              );
            }

            if (session.isComplete) {
              return QuizCompletionView(
                session: session,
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
                              'Question ${session.currentIndex + 1} of ${session.totalQuestions}',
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
                            'Quiz progress: ${session.answers.length} of ${session.totalQuestions} answered',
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
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        LexivoraCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          question.word.partOfSpeech,
                                          style: textTheme.labelSmall?.copyWith(
                                            color: AppColors.primary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: AppSpacing.xs),
                                        Text(
                                          question.word.word,
                                          style: textTheme.displayMedium,
                                        ),
                                        const SizedBox(height: AppSpacing.xxs),
                                        PronunciationDisplay.fromPronunciation(
                                          pronunciation:
                                              question.word.pronunciation,
                                          fallbackPhonetic:
                                              question.word.phonetic,
                                          compact: true,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  AudioIconButton(word: question.word),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                'Choose the best meaning.',
                                style: textTheme.bodyMedium,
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
                            child: _QuizOptionCard(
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
                        ? 'Finish quiz'
                        : 'Next question',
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

class _QuizOptionCard extends StatelessWidget {
  const _QuizOptionCard({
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
        crossAxisAlignment: CrossAxisAlignment.start,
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
              style: textTheme.bodyLarge?.copyWith(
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
