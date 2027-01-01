import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/widgets/lexivora_card.dart';
import '../../domain/localized_meaning.dart';
import '../../domain/vocabulary_word.dart';
import 'audio_playback_button.dart';
import 'localized_meaning_block.dart';
import 'pronunciation_display.dart';

/// Clean editorial vocabulary card used on Today and Vocabulary screens.
class WordCard extends StatelessWidget {
  const WordCard({
    super.key,
    required this.word,
    required this.onTap,
    this.isCompleted = false,
    this.isSelected = false,
    this.showAudioButton = false,
    this.showDefinition = true,
    this.meaningLanguage = MeaningLanguage.english,
  });

  final VocabularyWord word;
  final VoidCallback onTap;
  final bool isCompleted;
  final bool isSelected;
  final bool showAudioButton;
  final bool showDefinition;
  final MeaningLanguage meaningLanguage;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final highlighted = isSelected || isCompleted;

    return LexivoraCard(
      onTap: onTap,
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: showDefinition ? AppSpacing.md : AppSpacing.sm + 4,
      ),
      backgroundColor: highlighted ? AppColors.primaryTint : AppColors.surface,
      borderColor: highlighted ? AppColors.primary : AppColors.border,
      semanticLabel:
          '${word.word}, ${word.partOfSpeech}${isSelected ? ', selected' : ''}${isCompleted ? ', learned' : ''}',
      child: Row(
        crossAxisAlignment: showDefinition
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xxs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      word.partOfSpeech,
                      style: textTheme.labelSmall?.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      word.difficulty.label,
                      style: textTheme.labelSmall?.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                    if (isCompleted)
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 16,
                        color: AppColors.primary,
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  word.word,
                  style:
                      (showDefinition
                              ? textTheme.titleLarge
                              : textTheme.titleMedium)
                          ?.copyWith(
                            color: isSelected
                                ? AppColors.primary
                                : AppColors.textPrimary,
                          ),
                ),
                if (word.displayPhonetic != null) ...[
                  const SizedBox(height: AppSpacing.xxs),
                  PronunciationDisplay.fromPronunciation(
                    pronunciation: word.pronunciation,
                    fallbackPhonetic: word.phonetic,
                    compact: true,
                  ),
                ],
                if (showDefinition) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    word.definition,
                    style: textTheme.bodyMedium,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  LocalizedMeaningBlock(
                    word: word,
                    language: meaningLanguage,
                    compact: true,
                  ),
                ],
              ],
            ),
          ),
          if (showAudioButton) ...[
            const SizedBox(width: AppSpacing.sm),
            AudioIconButton(word: word),
          ] else if (!showDefinition) ...[
            const SizedBox(width: AppSpacing.xs),
            Icon(
              isSelected
                  ? Icons.keyboard_arrow_down_rounded
                  : Icons.chevron_right_rounded,
              size: 20,
              color: isSelected ? AppColors.primary : AppColors.textMuted,
            ),
          ],
        ],
      ),
    );
  }
}
