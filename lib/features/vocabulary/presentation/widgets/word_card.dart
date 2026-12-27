import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/widgets/lexivora_card.dart';
import '../../domain/vocabulary_word.dart';
import 'audio_playback_button.dart';

/// Clean editorial vocabulary card used on Today and Vocabulary screens.
class WordCard extends StatelessWidget {
  const WordCard({
    super.key,
    required this.word,
    required this.onTap,
    this.isCompleted = false,
    this.showAudioButton = false,
  });

  final VocabularyWord word;
  final VoidCallback onTap;
  final bool isCompleted;
  final bool showAudioButton;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return LexivoraCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      backgroundColor: isCompleted ? AppColors.primaryTint : AppColors.surface,
      borderColor: isCompleted ? AppColors.primary : AppColors.border,
      semanticLabel:
          '${word.word}, ${word.partOfSpeech}${isCompleted ? ', learned' : ''}',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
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
                Text(word.word, style: textTheme.titleLarge),
                if (word.phonetic != null) ...[
                  const SizedBox(height: AppSpacing.xxs),
                  Text(word.phonetic!, style: textTheme.bodySmall),
                ],
                const SizedBox(height: AppSpacing.sm),
                Text(
                  word.definition,
                  style: textTheme.bodyMedium,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (showAudioButton) ...[
            const SizedBox(width: AppSpacing.sm),
            AudioIconButton(word: word),
          ],
        ],
      ),
    );
  }
}
