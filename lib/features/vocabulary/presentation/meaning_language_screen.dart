import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/responsive_page.dart';
import '../application/meaning_language_controller.dart';
import '../domain/localized_meaning.dart';

/// Allows learners to choose the vocabulary meaning language (English, Hindi,
/// or Tamil). Changing this preference never modifies learning progress,
/// streaks, 30-day challenge, learning level, or TTS pronunciation accent.
class MeaningLanguageScreen extends ConsumerWidget {
  const MeaningLanguageScreen({super.key});

  void _handleBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.practice);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(meaningLanguageProvider);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => _handleBack(context),
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('Meaning language'),
      ),
      body: ResponsivePage(
        safeTop: false,
        padding: EdgeInsets.zero,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageHorizontal,
            AppSpacing.sm,
            AppSpacing.pageHorizontal,
            AppSpacing.xl,
          ),
          children: [
            Text(
              'Choose the language used for vocabulary explanations alongside English definitions.',
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.lg),
            for (final language in MeaningLanguage.values) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: LexivoraCard(
                  onTap: () async {
                    await ref
                        .read(meaningLanguageProvider.notifier)
                        .selectLanguage(language);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          content: Text(
                            'Meaning language set to ${language.englishLabel}.',
                          ),
                        ),
                      );
                  },
                  padding: const EdgeInsets.all(AppSpacing.md),
                  backgroundColor: selected == language
                      ? AppColors.primaryTint
                      : AppColors.surface,
                  borderColor: selected == language
                      ? AppColors.primary
                      : AppColors.border,
                  semanticLabel:
                      '${language.englishLabel}${language == MeaningLanguage.english ? '' : ', ${language.nativeLabel}'}${selected == language ? ', selected' : ''}',
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              language.englishLabel,
                              style: textTheme.titleSmall?.copyWith(
                                color: selected == language
                                    ? AppColors.primary
                                    : AppColors.textPrimary,
                              ),
                            ),
                            if (language != MeaningLanguage.english) ...[
                              const SizedBox(height: 2),
                              Text(
                                language.nativeLabel,
                                style: textTheme.bodyMedium?.copyWith(
                                  color: AppColors.textSecondary,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Icon(
                        selected == language
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        size: 22,
                        color: selected == language
                            ? AppColors.primary
                            : AppColors.borderStrong,
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Text(
              'English words, examples, quizzes, and pronunciation accents stay unchanged. Hindi and Tamil meanings are provided for learning support and remain marked for native editorial review.',
              style: textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
