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
import '../../practice/application/learning_level_controller.dart';
import '../../practice/domain/learning_level.dart';
import '../../vocabulary/application/vocabulary_providers.dart';
import '../application/speaking_providers.dart';
import '../domain/speaking_models.dart';

/// Displays selectable exercises for a speaking category with level filtering
/// and both single-item and full-session launch options.
class SpeakingExerciseSelectionScreen extends ConsumerStatefulWidget {
  const SpeakingExerciseSelectionScreen({
    super.key,
    required this.exerciseTypeKey,
  });

  final String exerciseTypeKey;

  @override
  ConsumerState<SpeakingExerciseSelectionScreen> createState() =>
      _SpeakingExerciseSelectionScreenState();
}

class _SpeakingExerciseSelectionScreenState
    extends ConsumerState<SpeakingExerciseSelectionScreen> {
  LearningLevel? _selectedFilter;
  bool _initializedFilter = false;

  void _handleBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.speaking);
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = SpeakingExerciseType.tryFromKey(widget.exerciseTypeKey);
    if (type == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          leading: IconButton(
            onPressed: () => _handleBack(context),
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          title: const Text('Speaking'),
        ),
        body: AppErrorView(
          message: 'That speaking category could not be found.',
          retryLabel: 'Back to Speaking',
          onRetry: () => context.go(AppRoutes.speaking),
        ),
      );
    }

    final preferredLevel = ref.watch(learningLevelProvider).level;
    if (!_initializedFilter) {
      _initializedFilter = true;
      _selectedFilter = preferredLevel;
    }

    final wordsAsync = ref.watch(allPublishedWordsProvider);
    final generator = ref.watch(speakingExerciseGeneratorProvider);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => _handleBack(context),
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(type.label),
      ),
      body: ResponsivePage(
        safeTop: false,
        padding: EdgeInsets.zero,
        child: wordsAsync.when(
          loading: () => const AppLoadingView(message: 'Loading exercises'),
          error: (_, _) => AppErrorView(
            message: 'We could not load speaking exercises right now.',
            onRetry: () => ref.invalidate(allPublishedWordsProvider),
          ),
          data: (words) {
            final exercises = generator.listExercises(
              type: type,
              words: words,
              levelFilter: _selectedFilter,
            );
            final visibleExercises = exercises.take(25).toList();

            return Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.pageHorizontal,
                      AppSpacing.sm,
                      AppSpacing.pageHorizontal,
                      AppSpacing.lg,
                    ),
                    children: [
                      Text(type.description, style: textTheme.bodyMedium),
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          _LevelFilterChip(
                            label: 'All',
                            selected: _selectedFilter == null,
                            onSelected: () =>
                                setState(() => _selectedFilter = null),
                          ),
                          for (final level in LearningLevel.values)
                            _LevelFilterChip(
                              label: level.label,
                              selected: _selectedFilter == level,
                              onSelected: () =>
                                  setState(() => _selectedFilter = level),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      LexivoraPrimaryButton(
                        label: type == SpeakingExerciseType.conversation
                            ? 'Start 5-prompt session'
                            : 'Start 5-item session',
                        icon: Icons.mic_none_rounded,
                        onPressed: exercises.isEmpty
                            ? null
                            : () async {
                                await ref
                                    .read(speakingSessionProvider.notifier)
                                    .startSession(
                                      type: type,
                                      words: words,
                                      preferredLevel:
                                          _selectedFilter ?? preferredLevel,
                                    );
                                if (!context.mounted) return;
                                context.push(AppRoutes.speakingSession);
                              },
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        exercises.length > visibleExercises.length
                            ? 'Showing ${visibleExercises.length} of ${exercises.length} exercises'
                            : '${exercises.length} exercises available',
                        style: textTheme.bodySmall,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      if (visibleExercises.isEmpty)
                        const AppEmptyView(
                          title: 'No exercises found',
                          message: 'Try selecting another difficulty level to see more exercises.',
                        )
                      else
                        ...visibleExercises.map(
                          (exercise) => Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.sm,
                            ),
                            child: _ExerciseTile(
                              exercise: exercise,
                              onTap: () async {
                                await ref
                                    .read(speakingSessionProvider.notifier)
                                    .startSingleExercise(exercise);
                                if (!context.mounted) return;
                                context.push(AppRoutes.speakingSession);
                              },
                            ),
                          ),
                        ),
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

class _LevelFilterChip extends StatelessWidget {
  const _LevelFilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
      selectedColor: AppColors.primaryTint,
      backgroundColor: AppColors.surface,
      labelStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: selected ? AppColors.primary : AppColors.textPrimary,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
      ),
      side: BorderSide(color: selected ? AppColors.primary : AppColors.border),
      shape: const RoundedRectangleBorder(borderRadius: AppRadii.pillBorder),
    );
  }
}

class _ExerciseTile extends StatelessWidget {
  const _ExerciseTile({required this.exercise, required this.onTap});

  final SpeakingExercise exercise;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return LexivoraCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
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
                    Text(exercise.title, style: textTheme.titleSmall),
                    Text(
                      exercise.difficulty.label,
                      style: textTheme.labelSmall?.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  exercise.type == SpeakingExerciseType.wordPronunciation
                      ? (exercise.meaning ?? exercise.targetText)
                      : exercise.targetText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
        ],
      ),
    );
  }
}
