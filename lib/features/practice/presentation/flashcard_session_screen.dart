import 'dart:math';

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
import '../../../core/widgets/state_views.dart';
import '../../../shared/providers/app_providers.dart';
import '../../vocabulary/application/meaning_language_controller.dart';
import '../../vocabulary/domain/localized_meaning.dart';
import '../../vocabulary/domain/vocabulary_word.dart';
import '../../vocabulary/presentation/widgets/audio_playback_button.dart';
import '../../vocabulary/presentation/widgets/localized_meaning_block.dart';
import '../../vocabulary/presentation/widgets/pronunciation_display.dart';
import '../application/flashcard_session_controller.dart';
import '../application/review_providers.dart';
import '../domain/review_record.dart';
import 'widgets/flashcard_completion_view.dart';

/// Interactive front/back flashcard session with immediate spaced-repetition
/// persistence on every rating.
class FlashcardSessionScreen extends ConsumerStatefulWidget {
  const FlashcardSessionScreen({super.key});

  @override
  ConsumerState<FlashcardSessionScreen> createState() =>
      _FlashcardSessionScreenState();
}

class _FlashcardSessionScreenState
    extends ConsumerState<FlashcardSessionScreen> {
  bool _initialized = false;

  void _handleBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.practice);
    }
  }

  void _initializeIfNeeded(List<VocabularyWord> queue) {
    if (_initialized) return;
    _initialized = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(flashcardSessionProvider.notifier).startSession(queue);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final queueAsync = ref.watch(dueReviewQueueProvider);
    final records = ref.watch(reviewRecordsProvider).asData?.value ?? const {};
    final session = ref.watch(flashcardSessionProvider);
    final meaningLanguage = ref.watch(meaningLanguageProvider);
    final controller = ref.read(flashcardSessionProvider.notifier);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => _handleBack(context),
          tooltip: 'Close flashcards',
          icon: const Icon(Icons.close_rounded),
        ),
        title: const Text('Flashcards'),
      ),
      body: ResponsivePage(
        safeTop: false,
        padding: EdgeInsets.zero,
        child: queueAsync.when(
          loading: () => const AppLoadingView(message: 'Preparing flashcards'),
          error: (error, _) {
            final message = error is AppFailure
                ? error.message
                : 'We could not load your review queue. Please try again.';
            return AppErrorView(
              message: message,
              onRetry: () {
                _initialized = false;
                ref.invalidate(reviewRecordsProvider);
                ref.invalidate(dueReviewQueueProvider);
              },
            );
          },
          data: (queue) {
            if (!_initialized) {
              _initializeIfNeeded(queue);
              if (queue.isEmpty) {
                return AppEmptyView(
                  icon: Icons.check_circle_outline_rounded,
                  title: 'No cards due',
                  message: 'All words in the starter set are scheduled for a future day.',
                  actionLabel: 'Back to Practice',
                  onAction: () => _handleBack(context),
                );
              }
              return const AppLoadingView(message: 'Preparing flashcards');
            }

            if (session.totalCount == 0) {
              return AppEmptyView(
                icon: Icons.check_circle_outline_rounded,
                title: 'No cards due',
                message: 'All words in the starter set are scheduled for a future day.',
                actionLabel: 'Back to Practice',
                onAction: () => _handleBack(context),
              );
            }

            if (session.isComplete) {
              return FlashcardCompletionView(
                session: session,
                now: ref.watch(clockProvider)(),
                onDone: () => _handleBack(context),
              );
            }

            final card = session.currentCard!;
            final cardRecord = records[card.id];
            final disableAnimations = MediaQuery.disableAnimationsOf(context);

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
                              'Card ${session.currentIndex + 1} of ${session.totalCount}',
                              style: textTheme.bodySmall,
                            ),
                          ),
                          Text(
                            '${session.reviewedCount} rated',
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
                            'Flashcard progress: ${session.reviewedCount} of ${session.totalCount} rated',
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.pageHorizontal,
                      AppSpacing.md,
                      AppSpacing.pageHorizontal,
                      AppSpacing.md,
                    ),
                    child: AnimatedSwitcher(
                      duration: disableAnimations
                          ? Duration.zero
                          : AppMotion.normal,
                      transitionBuilder: (child, animation) {
                        return AnimatedBuilder(
                          animation: animation,
                          child: child,
                          builder: (context, child) {
                            final tilt = (1 - animation.value) * (pi / 18);
                            final transform = Matrix4.identity()
                              ..setEntry(3, 2, 0.001)
                              ..rotateY(tilt);
                            return Opacity(
                              opacity: animation.value.clamp(0.0, 1.0),
                              child: Transform(
                                alignment: Alignment.center,
                                transform: transform,
                                child: child,
                              ),
                            );
                          },
                        );
                      },
                      child: session.isRevealed
                          ? _CardBack(
                              key: ValueKey('back_${card.id}'),
                              word: card,
                              meaningLanguage: meaningLanguage,
                              onTapFront: controller.hideAnswer,
                            )
                          : _CardFront(
                              key: ValueKey('front_${card.id}'),
                              word: card,
                              onTapReveal: controller.revealAnswer,
                            ),
                    ),
                  ),
                ),
                if (session.errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.pageHorizontal,
                      vertical: AppSpacing.xs,
                    ),
                    child: Text(
                      session.errorMessage!,
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.error,
                      ),
                      textAlign: TextAlign.center,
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
                  child: session.isRevealed
                      ? _RatingBar(
                          isSubmitting: session.isSubmitting,
                          labelFor: (rating) => controller.previewIntervalLabel(
                            rating: rating,
                            currentRecord: cardRecord,
                          ),
                          onRate: controller.submitRating,
                        )
                      : LexivoraPrimaryButton(
                          label: 'Show answer',
                          onPressed: controller.revealAnswer,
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

class _CardFront extends StatelessWidget {
  const _CardFront({super.key, required this.word, required this.onTapReveal});

  final VocabularyWord word;
  final VoidCallback onTapReveal;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return LexivoraCard(
      onTap: onTapReveal,
      padding: const EdgeInsets.all(AppSpacing.lg),
      semanticLabel:
          'Flashcard front for ${word.word}. Tap to reveal definition.',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 240),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xxs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm + 4,
                          vertical: AppSpacing.xs,
                        ),
                        decoration: const BoxDecoration(
                          color: AppColors.primaryTint,
                          borderRadius: AppRadii.pillBorder,
                        ),
                        child: Text(
                          word.partOfSpeech,
                          style: textTheme.labelSmall?.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(word.difficulty.label, style: textTheme.bodySmall),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                AudioIconButton(word: word),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(word.word, style: textTheme.displayMedium),
                  const SizedBox(height: AppSpacing.xs),
                  PronunciationDisplay.fromPronunciation(
                    pronunciation: word.pronunciation,
                    fallbackPhonetic: word.phonetic,
                    showMissingFallback: true,
                  ),
                ],
              ),
            ),
            Text(
              'Tap card or “Show answer” to check meaning.',
              style: textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _CardBack extends StatelessWidget {
  const _CardBack({
    super.key,
    required this.word,
    required this.meaningLanguage,
    required this.onTapFront,
  });

  final VocabularyWord word;
  final MeaningLanguage meaningLanguage;
  final VoidCallback onTapFront;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return LexivoraCard(
      onTap: onTapFront,
      padding: const EdgeInsets.all(AppSpacing.lg),
      semanticLabel:
          'Flashcard back for ${word.word}: ${word.definition}. Tap to flip to front.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(word.word, style: textTheme.headlineSmall),
                    if (word.displayPhonetic != null)
                      PronunciationDisplay.fromPronunciation(
                        pronunciation: word.pronunciation,
                        fallbackPhonetic: word.phonetic,
                        compact: true,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              AudioIconButton(word: word),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          const Divider(),
          const SizedBox(height: AppSpacing.md),
          Text('Definition', style: textTheme.labelMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(word.definition, style: textTheme.bodyLarge),
          LocalizedMeaningBlock(word: word, language: meaningLanguage),
          if (word.examples.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Text('Example', style: textTheme.labelMedium),
            const SizedBox(height: AppSpacing.xs),
            Text(
              word.examples.first,
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
          if (word.synonyms.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Text('Synonyms', style: textTheme.labelMedium),
            const SizedBox(height: AppSpacing.xs),
            Text(word.synonyms.join(', '), style: textTheme.bodyMedium),
          ],
          if (word.antonyms.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Text('Antonyms', style: textTheme.labelMedium),
            const SizedBox(height: AppSpacing.xs),
            Text(word.antonyms.join(', '), style: textTheme.bodyMedium),
          ],
        ],
      ),
    );
  }
}

class _RatingBar extends StatelessWidget {
  const _RatingBar({
    required this.isSubmitting,
    required this.labelFor,
    required this.onRate,
  });

  final bool isSubmitting;
  final String Function(ReviewRating rating) labelFor;
  final ValueChanged<ReviewRating> onRate;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final useCompactGrid = constraints.maxWidth < 360;
        if (useCompactGrid) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _RatingButton(
                      rating: ReviewRating.again,
                      intervalLabel: labelFor(ReviewRating.again),
                      enabled: !isSubmitting,
                      onPressed: () => onRate(ReviewRating.again),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _RatingButton(
                      rating: ReviewRating.hard,
                      intervalLabel: labelFor(ReviewRating.hard),
                      enabled: !isSubmitting,
                      onPressed: () => onRate(ReviewRating.hard),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: _RatingButton(
                      rating: ReviewRating.good,
                      intervalLabel: labelFor(ReviewRating.good),
                      enabled: !isSubmitting,
                      onPressed: () => onRate(ReviewRating.good),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _RatingButton(
                      rating: ReviewRating.easy,
                      intervalLabel: labelFor(ReviewRating.easy),
                      enabled: !isSubmitting,
                      onPressed: () => onRate(ReviewRating.easy),
                    ),
                  ),
                ],
              ),
            ],
          );
        }

        return Row(
          children: [
            for (var i = 0; i < ReviewRating.values.length; i++) ...[
              if (i > 0) const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: _RatingButton(
                  rating: ReviewRating.values[i],
                  intervalLabel: labelFor(ReviewRating.values[i]),
                  enabled: !isSubmitting,
                  onPressed: () => onRate(ReviewRating.values[i]),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _RatingButton extends StatelessWidget {
  const _RatingButton({
    required this.rating,
    required this.intervalLabel,
    required this.enabled,
    required this.onPressed,
  });

  final ReviewRating rating;
  final String intervalLabel;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final (bg, fg, border) = switch (rating) {
      ReviewRating.again => (
        AppColors.errorTint,
        AppColors.error,
        AppColors.error,
      ),
      ReviewRating.hard => (
        AppColors.surface,
        AppColors.textPrimary,
        AppColors.borderStrong,
      ),
      ReviewRating.good => (
        AppColors.primaryTint,
        AppColors.primary,
        AppColors.primary,
      ),
      ReviewRating.easy => (
        AppColors.primary,
        AppColors.surface,
        AppColors.primary,
      ),
    };

    return Semantics(
      button: true,
      enabled: enabled,
      label: '${rating.label}, next review $intervalLabel',
      child: Material(
        color: enabled ? bg : AppColors.border,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.controlBorder,
          side: BorderSide(color: enabled ? border : AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onPressed : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSpacing.buttonHeight,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: AppSpacing.sm,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    rating.label,
                    style: textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: enabled ? fg : AppColors.textMuted,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    intervalLabel,
                    style: textTheme.labelSmall?.copyWith(
                      fontSize: 11,
                      color: enabled
                          ? (rating == ReviewRating.easy
                                ? AppColors.accent
                                : AppColors.textSecondary)
                          : AppColors.textMuted,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
