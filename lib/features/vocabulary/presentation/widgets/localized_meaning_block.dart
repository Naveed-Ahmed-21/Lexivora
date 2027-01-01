import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../domain/localized_meaning.dart';
import '../../domain/vocabulary_word.dart';

/// Displays a localized meaning explanation beneath the canonical English
/// definition when a non-English [language] is selected and available.
///
/// Renders nothing when [language] is English or when no non-empty translation
/// exists (never displays blank placeholders).
class LocalizedMeaningBlock extends StatelessWidget {
  const LocalizedMeaningBlock({
    super.key,
    required this.word,
    required this.language,
    this.compact = false,
  });

  final VocabularyWord word;
  final MeaningLanguage language;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (language == MeaningLanguage.english) {
      return const SizedBox.shrink();
    }
    final localized = word.localizedMeaningFor(language.code);
    if (localized == null || localized.meaning.trim().isEmpty) {
      return const SizedBox.shrink();
    }

    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: EdgeInsets.only(top: compact ? AppSpacing.xs : AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 2),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs + 2,
              vertical: 2,
            ),
            decoration: const BoxDecoration(
              color: AppColors.primaryTint,
              borderRadius: AppRadii.pillBorder,
            ),
            child: Text(
              language.shortCode,
              style: textTheme.labelSmall?.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
                fontSize: 10,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs + 2),
          Expanded(
            child: Text(
              localized.meaning,
              maxLines: compact ? 2 : null,
              overflow: compact ? TextOverflow.ellipsis : null,
              style: (compact ? textTheme.bodySmall : textTheme.bodyMedium)
                  ?.copyWith(color: AppColors.textPrimary, height: 1.45),
            ),
          ),
        ],
      ),
    );
  }
}
