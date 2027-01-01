import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/lexivora_button.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/state_views.dart';
import '../application/meaning_language_controller.dart';
import '../application/vocabulary_providers.dart';
import '../domain/localized_meaning.dart';
import '../domain/vocabulary_word.dart';
import 'widgets/audio_playback_button.dart';
import 'widgets/localized_meaning_block.dart';
import 'widgets/pronunciation_display.dart';

/// Detailed word view displaying all available dictionary fields honestly.
class WordDetailScreen extends ConsumerWidget {
  const WordDetailScreen({super.key, required this.wordId});

  final String wordId;

  void _handleBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.today);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wordAsync = ref.watch(wordDetailProvider(wordId));
    final dailySession = ref.watch(dailySessionProvider).asData?.value;
    final meaningLanguage = ref.watch(meaningLanguageProvider);

    final isInDailySession =
        dailySession?.words.any((w) => w.id == wordId) ?? false;
    final isCompleted = dailySession?.isWordCompleted(wordId) ?? false;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => _handleBack(context),
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: ResponsivePage(
        safeTop: false,
        padding: EdgeInsets.zero,
        child: wordAsync.when(
          loading: () => const AppLoadingView(message: 'Loading word details'),
          error: (_, _) => AppErrorView(
            message: 'We could not load this word right now.',
            onRetry: () => ref.invalidate(wordDetailProvider(wordId)),
          ),
          data: (word) {
            if (word == null) {
              return AppEmptyView(
                title: 'Word not found',
                message: 'This entry is not available in the starter dataset.',
                actionLabel: 'Go back',
                onAction: () => _handleBack(context),
              );
            }

            return Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.pageHorizontal,
                      AppSpacing.xs,
                      AppSpacing.pageHorizontal,
                      AppSpacing.xl,
                    ),
                    child: _WordDetailBody(
                      word: word,
                      meaningLanguage: meaningLanguage,
                    ),
                  ),
                ),
                if (isInDailySession) ...[
                  const Divider(),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.pageHorizontal,
                      AppSpacing.md,
                      AppSpacing.pageHorizontal,
                      AppSpacing.md,
                    ),
                    child: isCompleted
                        ? LexivoraSecondaryButton(
                            label: 'Learned — tap to unmark',
                            icon: Icons.check_circle_rounded,
                            onPressed: () => ref
                                .read(dailySessionProvider.notifier)
                                .toggleWordCompleted(word.id),
                          )
                        : LexivoraPrimaryButton(
                            label: 'Mark as learned',
                            icon: Icons.check_rounded,
                            onPressed: () => ref
                                .read(dailySessionProvider.notifier)
                                .toggleWordCompleted(word.id),
                          ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _WordDetailBody extends StatelessWidget {
  const _WordDetailBody({required this.word, required this.meaningLanguage});

  final VocabularyWord word;
  final MeaningLanguage meaningLanguage;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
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
        const SizedBox(height: AppSpacing.sm),
        Text(word.word, style: textTheme.displayLarge),
        const SizedBox(height: AppSpacing.xs),
        PronunciationDisplay.fromPronunciation(
          pronunciation: word.pronunciation,
          fallbackPhonetic: word.phonetic,
          showMissingFallback: true,
        ),
        const SizedBox(height: AppSpacing.md),
        AudioPlaybackCard(word: word),
        const SizedBox(height: AppSpacing.lg),
        LexivoraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Definition', style: textTheme.titleSmall),
              const SizedBox(height: AppSpacing.sm),
              Text(word.definition, style: textTheme.bodyLarge),
              LocalizedMeaningBlock(word: word, language: meaningLanguage),
            ],
          ),
        ),
        if (word.examples.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          Text('Examples', style: textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          LexivoraCard(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < word.examples.length; i++) ...[
                  if (i > 0) ...[
                    const SizedBox(height: AppSpacing.md),
                    const Divider(),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  Text(
                    word.examples[i],
                    style: textTheme.bodyLarge?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (word.synonyms.any((item) => item.trim().isNotEmpty)) ...[
          const SizedBox(height: AppSpacing.lg),
          _RelatedWordsSection(
            title: 'Synonyms',
            items: word.synonyms
                .map((item) => item.trim())
                .where((item) => item.isNotEmpty)
                .toList(),
          ),
        ],
        if (word.antonyms.any((item) => item.trim().isNotEmpty)) ...[
          const SizedBox(height: AppSpacing.lg),
          _RelatedWordsSection(
            title: 'Antonyms',
            items: word.antonyms
                .map((item) => item.trim())
                .where((item) => item.isNotEmpty)
                .toList(),
          ),
        ],
      ],
    );
  }
}

class _RelatedWordsSection extends StatelessWidget {
  const _RelatedWordsSection({required this.title, required this.items});

  final String title;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: textTheme.titleMedium),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: items
              .map(
                (item) => Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: AppRadii.pillBorder,
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    item,
                    style: textTheme.bodyMedium?.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              )
              .toList(),
        ),
      ],
    );
  }
}
