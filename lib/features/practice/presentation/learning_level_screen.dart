import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/responsive_page.dart';
import '../application/learning_level_controller.dart';
import '../domain/learning_level.dart';

/// Allows learners to select and persist their English proficiency level.
class LearningLevelScreen extends ConsumerWidget {
  const LearningLevelScreen({super.key});

  void _handleBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.practice);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final levelState = ref.watch(learningLevelProvider);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => _handleBack(context),
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('Learning level'),
      ),
      body: ResponsivePage(
        safeTop: false,
        padding: EdgeInsets.zero,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageHorizontal,
            AppSpacing.md,
            AppSpacing.pageHorizontal,
            AppSpacing.xl,
          ),
          children: [
            Text(
              'Choose the level that matches where you feel most comfortable right now.',
              style: textTheme.bodyLarge?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              levelState.hasExplicitSelection
                  ? 'Current selection: ${levelState.level.label}. You can adjust this anytime.'
                  : 'Default starting level is ${LearningLevel.defaultFallback.label} until you pick one below.',
              style: textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.lg),
            ...LearningLevel.values.map((level) {
              final isSelected = levelState.level == level;
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: LexivoraCard(
                  onTap: () async {
                    await ref
                        .read(learningLevelProvider.notifier)
                        .selectLevel(level);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          content: Text(
                            'Learning level set to ${level.label}. New sessions '
                            'will prioritize ${level.label} words.',
                          ),
                        ),
                      );
                  },
                  padding: const EdgeInsets.all(AppSpacing.md),
                  backgroundColor: isSelected
                      ? AppColors.primaryTint
                      : AppColors.surface,
                  borderColor: isSelected
                      ? AppColors.primary
                      : AppColors.border,
                  semanticLabel:
                      '${level.label}${isSelected ? ', selected' : ''}',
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
                                  level.label,
                                  style: textTheme.titleMedium?.copyWith(
                                    color: isSelected
                                        ? AppColors.primary
                                        : AppColors.textPrimary,
                                  ),
                                ),
                                if (isSelected)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: AppSpacing.sm,
                                      vertical: AppSpacing.xxs,
                                    ),
                                    decoration: const BoxDecoration(
                                      color: AppColors.primary,
                                      borderRadius: AppRadii.pillBorder,
                                    ),
                                    child: Text(
                                      levelState.hasExplicitSelection
                                          ? 'Selected'
                                          : 'Default',
                                      style: textTheme.labelSmall?.copyWith(
                                        color: AppColors.surface,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              level.description,
                              style: textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xxs),
                        child: Icon(
                          isSelected
                              ? Icons.check_circle_rounded
                              : Icons.circle_outlined,
                          size: 22,
                          color: isSelected
                              ? AppColors.primary
                              : AppColors.borderStrong,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
