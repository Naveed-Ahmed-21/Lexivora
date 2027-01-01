import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/lexivora_progress_indicator.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/state_views.dart';
import '../application/achievement_providers.dart';
import '../domain/achievements_and_weekly.dart';

/// Displays full details and progress for a single local achievement.
class AchievementDetailScreen extends ConsumerWidget {
  const AchievementDetailScreen({super.key, required this.achievementId});

  final String achievementId;

  void _handleBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.progress);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progressList = ref.watch(achievementProgressListProvider);
    AchievementProgress? item;
    for (final entry in progressList) {
      if (entry.definition.id == achievementId) {
        item = entry;
        break;
      }
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => _handleBack(context),
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('Achievement'),
      ),
      body: ResponsivePage(
        safeTop: false,
        padding: EdgeInsets.zero,
        child: item == null
            ? AppEmptyView(
                title: 'Achievement not found',
                message: 'We could not find details for that achievement.',
                icon: Icons.emoji_events_outlined,
                actionLabel: 'Back to progress',
                onAction: () => _handleBack(context),
              )
            : _AchievementDetailBody(progress: item),
      ),
    );
  }
}

class _AchievementDetailBody extends StatelessWidget {
  const _AchievementDetailBody({required this.progress});

  final AchievementProgress progress;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final def = progress.definition;
    final unlocked = progress.isUnlocked;
    final unlockedAt = progress.unlockedAt;
    final formattedDate = unlockedAt == null
        ? null
        : DateFormat('d MMM y · HH:mm').format(unlockedAt);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageHorizontal,
        AppSpacing.sm,
        AppSpacing.pageHorizontal,
        AppSpacing.xl,
      ),
      children: [
        LexivoraCard(
          backgroundColor: unlocked ? AppColors.primaryTint : AppColors.surface,
          borderColor: unlocked ? AppColors.primary : AppColors.border,
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: unlocked
                          ? AppColors.primary
                          : AppColors.surfaceMuted,
                      borderRadius: AppRadii.cardBorder,
                    ),
                    child: Icon(
                      unlocked
                          ? Icons.workspace_premium_rounded
                          : Icons.lock_outline_rounded,
                      color: unlocked ? AppColors.surface : AppColors.textMuted,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xxs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _StatusChip(
                              label: unlocked ? 'Unlocked' : 'Locked',
                              highlighted: unlocked,
                            ),
                            _StatusChip(
                              label: def.category.label,
                              highlighted: false,
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(def.title, style: textTheme.headlineSmall),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Text(def.description, style: textTheme.bodyLarge),
              if (unlocked && formattedDate != null) ...[
                const SizedBox(height: AppSpacing.md),
                const Divider(),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    const Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        'Unlocked on $formattedDate',
                        style: textTheme.bodyMedium?.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        LexivoraCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Progress', style: textTheme.titleMedium),
              const SizedBox(height: AppSpacing.sm),
              LexivoraProgressBar(
                value: unlocked ? 1.0 : progress.ratio,
                height: 8,
                fillColor: AppColors.primary,
                semanticLabel:
                    '${def.title}: ${progress.clampedCurrent} of ${progress.target}',
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.xxs,
                children: [
                  Text(
                    '${progress.clampedCurrent} / ${progress.target}',
                    style: textTheme.titleSmall?.copyWith(
                      color: unlocked
                          ? AppColors.primary
                          : AppColors.textPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    unlocked ? 'Completed' : 'In progress',
                    style: textTheme.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              const Divider(),
              const SizedBox(height: AppSpacing.sm),
              Text('Unlock condition', style: textTheme.titleSmall),
              const SizedBox(height: AppSpacing.xxs),
              Text(def.unlockCondition, style: textTheme.bodyMedium),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.highlighted});

  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: highlighted ? AppColors.primary : AppColors.surfaceMuted,
        borderRadius: AppRadii.controlBorder,
      ),
      child: Text(
        label,
        style: textTheme.labelSmall?.copyWith(
          color: highlighted ? AppColors.surface : AppColors.textSecondary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
