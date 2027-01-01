import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/lexivora_progress_indicator.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/state_views.dart';
import '../../vocabulary/application/meaning_language_controller.dart';
import '../../vocabulary/application/vocabulary_providers.dart';
import '../../vocabulary/domain/vocabulary_word.dart';
import '../../vocabulary/presentation/widgets/localized_meaning_block.dart';
import '../application/learning_level_controller.dart';
import '../application/matching_providers.dart';
import 'widgets/practice_result_view.dart';

/// Interactive word-to-meaning matching exercise screen.
class MatchingSessionScreen extends ConsumerStatefulWidget {
  const MatchingSessionScreen({super.key});

  @override
  ConsumerState<MatchingSessionScreen> createState() =>
      _MatchingSessionScreenState();
}

class _MatchingSessionScreenState extends ConsumerState<MatchingSessionScreen> {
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
            .read(matchingSessionProvider.notifier)
            .startRound(words: words, preferredLevel: level);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final wordsAsync = ref.watch(allPublishedWordsProvider);
    final session = ref.watch(matchingSessionProvider);
    final meaningLanguage = ref.watch(meaningLanguageProvider);
    final controller = ref.read(matchingSessionProvider.notifier);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => _handleBack(context),
          tooltip: 'Close matching',
          icon: const Icon(Icons.close_rounded),
        ),
        title: const Text('Word matching'),
      ),
      body: ResponsivePage(
        safeTop: false,
        padding: EdgeInsets.zero,
        child: wordsAsync.when(
          loading: () => const AppLoadingView(message: 'Preparing matching'),
          error: (_, _) => AppErrorView(
            message: 'We could not load vocabulary for matching.',
            onRetry: () {
              _initialized = false;
              ref.invalidate(allPublishedWordsProvider);
            },
          ),
          data: (words) {
            if (!_initialized) {
              _initializeIfNeeded(words);
              return const AppLoadingView(message: 'Preparing matching');
            }

            if (session.round.isEmpty) {
              return AppEmptyView(
                icon: Icons.compare_arrows_rounded,
                title: 'Not enough words to match',
                message: 'Word matching needs at least two words with distinct definitions.',
                actionLabel: 'Back to Practice',
                onAction: () => _handleBack(context),
              );
            }

            if (session.isComplete) {
              final extraNote = session.incorrectAttempts == 0
                  ? 'Zero incorrect attempts.'
                  : session.incorrectAttempts == 1
                  ? '1 incorrect pairing attempt during this round.'
                  : '${session.incorrectAttempts} incorrect pairing attempts during this round.';
              return PracticeResultView(
                title: 'Matching complete',
                score: session.score,
                total: session.totalPairs,
                answers: session.orderedAnswers,
                isSaved: session.savedAttempt != null,
                isSubmitting: session.isSubmitting,
                errorMessage: session.errorMessage,
                extraNote: extraNote,
                onRetrySave: controller.retryPersist,
                onDone: () => _handleBack(context),
              );
            }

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
                              '${session.matchedCount} of ${session.totalPairs} matched',
                              style: textTheme.bodySmall,
                            ),
                          ),
                          Text(
                            'Misses ${session.incorrectAttempts}',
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
                            'Matching progress: ${session.matchedCount} of ${session.totalPairs} pairs matched',
                      ),
                    ],
                  ),
                ),
                if (session.lastFeedbackMessage != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.pageHorizontal,
                      0,
                      AppSpacing.pageHorizontal,
                      AppSpacing.sm,
                    ),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                      decoration: BoxDecoration(
                        color: session.lastFeedbackCorrect == true
                            ? AppColors.primaryTint
                            : AppColors.errorTint,
                        borderRadius: AppRadii.controlBorder,
                        border: Border.all(
                          color: session.lastFeedbackCorrect == true
                              ? AppColors.primary
                              : AppColors.error,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            session.lastFeedbackMessage!,
                            style: textTheme.bodySmall?.copyWith(
                              color: session.lastFeedbackCorrect == true
                                  ? AppColors.primary
                                  : AppColors.error,
                            ),
                          ),
                          if (session.lastFeedbackCorrect == true &&
                              session.lastMatchedWordId != null)
                            Builder(
                              builder: (context) {
                                final matchedWord = words
                                    .where(
                                      (w) => w.id == session.lastMatchedWordId,
                                    )
                                    .firstOrNull;
                                if (matchedWord == null) {
                                  return const SizedBox.shrink();
                                }
                                return LocalizedMeaningBlock(
                                  word: matchedWord,
                                  language: meaningLanguage,
                                  compact: true,
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.pageHorizontal,
                      AppSpacing.xs,
                      AppSpacing.pageHorizontal,
                      AppSpacing.xl,
                    ),
                    children: [
                      Text('Words', style: textTheme.titleSmall),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: session.round.shuffledWords.map((item) {
                          final isMatched = session.matchedWordIds.contains(
                            item.wordId,
                          );
                          final isSelected =
                              session.selectedWordId == item.wordId;
                          return _WordChipCard(
                            label: item.word,
                            isMatched: isMatched,
                            isSelected: isSelected,
                            onTap: isMatched
                                ? null
                                : () => controller.selectWord(item.wordId),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text('Meanings', style: textTheme.titleSmall),
                      const SizedBox(height: AppSpacing.sm),
                      ...session.round.shuffledMeanings.map((item) {
                        final isMatched = session.matchedWordIds.contains(
                          item.wordId,
                        );
                        final isSelected =
                            session.selectedMeaningWordId == item.wordId;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: LexivoraCard(
                            onTap: isMatched
                                ? null
                                : () => controller.selectMeaning(item.wordId),
                            padding: const EdgeInsets.all(AppSpacing.md),
                            backgroundColor: isMatched
                                ? AppColors.surfaceMuted
                                : isSelected
                                ? AppColors.primaryTint
                                : AppColors.surface,
                            borderColor: isMatched
                                ? AppColors.border
                                : isSelected
                                ? AppColors.primary
                                : AppColors.borderStrong,
                            semanticLabel:
                                'Meaning: ${item.definition}${isMatched ? ', matched' : ''}${isSelected ? ', selected' : ''}',
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item.definition,
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: isMatched
                                          ? AppColors.textMuted
                                          : AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                if (isMatched) ...[
                                  const SizedBox(width: AppSpacing.sm),
                                  const Icon(
                                    Icons.check_circle_rounded,
                                    size: 18,
                                    color: AppColors.primary,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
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

class _WordChipCard extends StatelessWidget {
  const _WordChipCard({
    required this.label,
    required this.isMatched,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isMatched;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final bg = isMatched
        ? AppColors.surfaceMuted
        : isSelected
        ? AppColors.primary
        : AppColors.surface;
    final fg = isMatched
        ? AppColors.textMuted
        : isSelected
        ? AppColors.surface
        : AppColors.textPrimary;
    final border = isMatched
        ? AppColors.border
        : isSelected
        ? AppColors.primary
        : AppColors.borderStrong;

    return Semantics(
      button: onTap != null,
      selected: isSelected,
      label: '$label${isMatched ? ', matched' : ''}',
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.controlBorder,
          side: BorderSide(color: border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm + 4,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: textTheme.titleSmall?.copyWith(color: fg)),
                if (isMatched) ...[
                  const SizedBox(width: AppSpacing.xs),
                  const Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: AppColors.primary,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
