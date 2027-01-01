import 'dart:math';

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
import '../../../shared/providers/app_providers.dart';
import '../../practice/application/learning_level_controller.dart';
import '../../practice/application/vocabulary_exposure_providers.dart';
import '../../practice/domain/learning_level.dart';
import '../../practice/domain/vocabulary_exposure.dart';
import '../../vocabulary/application/vocabulary_providers.dart';
import '../application/speaking_providers.dart';
import '../domain/speaking_models.dart';
import '../domain/structured_speaking_mode.dart';

/// Displays selectable exercises for either a core [SpeakingExerciseType] or a
/// [StructuredSpeakingMode] with level filtering that does not mutate the
/// learner's global preference.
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
  static final Random _browseRandom = Random();

  LearningLevel? _selectedFilter;
  bool _initializedFilter = false;
  late String _browseSeedKey;
  Map<String, VocabularyExposureRecord>? _browseExposureSnapshot;
  DateTime? _browseSnapshotNow;

  @override
  void initState() {
    super.initState();
    _browseSeedKey = _nextBrowseSeed();
  }

  String _nextBrowseSeed() {
    final now = DateTime.now().microsecondsSinceEpoch;
    return 'browse_${widget.exerciseTypeKey}_${now}_${_browseRandom.nextInt(1 << 20)}';
  }

  void _refreshBrowseSnapshot() {
    if (!mounted) return;
    setState(() {
      _browseSeedKey = _nextBrowseSeed();
      _browseExposureSnapshot = ref.read(vocabularyExposureProvider);
      _browseSnapshotNow = ref.read(clockProvider)();
    });
  }

  void _handleBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.speaking);
    }
  }

  @override
  Widget build(BuildContext context) {
    final structuredMode = StructuredSpeakingMode.tryFromKey(
      widget.exerciseTypeKey,
    );
    final type = structuredMode == null
        ? SpeakingExerciseType.tryFromKey(widget.exerciseTypeKey)
        : null;

    if (structuredMode == null && type == null) {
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
      _browseExposureSnapshot = ref.read(vocabularyExposureProvider);
      _browseSnapshotNow = ref.read(clockProvider)();
    }

    final generator = ref.watch(speakingExerciseGeneratorProvider);
    final textTheme = Theme.of(context).textTheme;

    if (structuredMode != null) {
      final exercises = generator.getStructuredExercises(
        mode: structuredMode,
        preferredLevel: preferredLevel,
        levelFilter: _selectedFilter,
        seedKey: _browseSeedKey,
        exposureRecords: _browseExposureSnapshot ?? const {},
        now: _browseSnapshotNow,
      );

      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          leading: IconButton(
            onPressed: () => _handleBack(context),
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          title: Text(structuredMode.label),
        ),
        body: ResponsivePage(
          safeTop: false,
          padding: EdgeInsets.zero,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageHorizontal,
              AppSpacing.sm,
              AppSpacing.pageHorizontal,
              AppSpacing.lg,
            ),
            children: [
              Text(structuredMode.description, style: textTheme.bodyMedium),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                'Curated self-practice prompts — not interactive AI roleplays.',
                style: textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.md),
              _buildFilterChips(),
              const SizedBox(height: AppSpacing.md),
              LexivoraPrimaryButton(
                label:
                    structuredMode == StructuredSpeakingMode.oneMinuteSpeaking
                    ? 'Start random topic'
                    : 'Start 5-prompt session',
                icon: Icons.mic_none_rounded,
                onPressed: exercises.isEmpty
                    ? null
                    : () async {
                        await ref
                            .read(speakingSessionProvider.notifier)
                            .startStructuredSession(
                              mode: structuredMode,
                              preferredLevel: preferredLevel,
                              levelFilter: _selectedFilter,
                              maxCount:
                                  structuredMode ==
                                      StructuredSpeakingMode.oneMinuteSpeaking
                                  ? 1
                                  : 5,
                            );
                        if (!context.mounted) return;
                        await context.push(AppRoutes.speakingSession);
                        _refreshBrowseSnapshot();
                      },
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                '${exercises.length} ${structuredMode == StructuredSpeakingMode.oneMinuteSpeaking ? "topics" : "exercises"} available',
                style: textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.sm),
              if (exercises.isEmpty)
                const AppEmptyView(
                  title: 'No exercises found',
                  message: 'Try selecting another difficulty level to see more exercises.',
                )
              else
                ...exercises.map(
                  (exercise) => Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: _ExerciseTile(
                      exercise: exercise,
                      onTap: () async {
                        await ref
                            .read(speakingSessionProvider.notifier)
                            .startSingleExercise(exercise);
                        if (!context.mounted) return;
                        await context.push(AppRoutes.speakingSession);
                        _refreshBrowseSnapshot();
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    final wordsAsync = ref.watch(allPublishedWordsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => _handleBack(context),
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(type!.label),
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
              seedKey: _browseSeedKey,
              exposureRecords: _browseExposureSnapshot ?? const {},
              now: _browseSnapshotNow,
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
                      _buildFilterChips(),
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
                                await context.push(AppRoutes.speakingSession);
                                _refreshBrowseSnapshot();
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
                                await context.push(AppRoutes.speakingSession);
                                _refreshBrowseSnapshot();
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

  Widget _buildFilterChips() {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        _LevelFilterChip(
          label: 'All',
          selected: _selectedFilter == null,
          onSelected: () => setState(() => _selectedFilter = null),
        ),
        for (final level in LearningLevel.values)
          _LevelFilterChip(
            label: level.label,
            selected: _selectedFilter == level,
            onSelected: () => setState(() => _selectedFilter = level),
          ),
      ],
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
    final durationSec = exercise.targetDurationSeconds;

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
                    if (durationSec != null && durationSec > 0)
                      Text(
                        exercise.structuredMode ==
                                StructuredSpeakingMode.oneMinuteSpeaking
                            ? '${durationSec}s target'
                            : '~${durationSec}s',
                        style: textTheme.labelSmall,
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  exercise.type == SpeakingExerciseType.wordPronunciation
                      ? (exercise.meaning ?? exercise.targetText)
                      : (exercise.scenario ?? exercise.targetText),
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
