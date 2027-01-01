import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/lexivora_button.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/lexivora_progress_indicator.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/state_views.dart';
import '../../practice/domain/learning_level.dart';
import '../../speaking/application/accent_controller.dart';
import '../../vocabulary/application/vocabulary_providers.dart';
import '../../vocabulary/domain/daily_session.dart';
import '../application/placement_controller.dart';
import '../domain/placement_assessment.dart';

/// Multi-step onboarding placement assessment covering:
/// 1. Introduction
/// 2. 9-question vocabulary check (3 Beginner, 3 Intermediate, 3 Advanced)
/// 3. Optional speaking readiness check (STT transcription only; skippable)
/// 4. Transparent placement result with manual level override
/// 5. Learning goal confirmation (10 words/day, commitment, level, accent)
class PlacementAssessmentScreen extends ConsumerStatefulWidget {
  const PlacementAssessmentScreen({super.key});

  @override
  ConsumerState<PlacementAssessmentScreen> createState() =>
      _PlacementAssessmentScreenState();
}

class _PlacementAssessmentScreenState
    extends ConsumerState<PlacementAssessmentScreen> {
  @override
  void initState() {
    super.initState();
    // Re-entering Placement check after a completed save must start cleanly at
    // the intro screen instead of stranding the learner on the old Goals step.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(placementSessionProvider).savedRecord != null) {
        ref.read(placementSessionProvider.notifier).reset();
      }
    });
  }

  void _handleClose() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.today);
    }
  }

  void _handleBack() {
    final state = ref.read(placementSessionProvider);
    final controller = ref.read(placementSessionProvider.notifier);
    switch (state.step) {
      case PlacementStep.intro:
        _handleClose();
      case PlacementStep.vocabulary:
        controller.previousQuestion();
      case PlacementStep.speaking:
        controller.backFromSpeaking();
      case PlacementStep.result:
        _handleClose();
      case PlacementStep.goals:
        controller.backToResult();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(placementSessionProvider);
    final savedRecord = ref.watch(savedPlacementRecordProvider);
    final controller = ref.read(placementSessionProvider.notifier);
    final wordsAsync = ref.watch(allPublishedWordsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          onPressed: state.step == PlacementStep.result
              ? _handleClose
              : _handleBack,
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('Placement check'),
      ),
      body: ResponsivePage(
        safeTop: false,
        padding: EdgeInsets.zero,
        child: wordsAsync.when(
          loading: () =>
              const AppLoadingView(message: 'Preparing placement check'),
          error: (_, _) => AppErrorView(
            message: 'We could not load vocabulary for the placement check.',
            onRetry: () => ref.invalidate(allPublishedWordsProvider),
          ),
          data: (words) => switch (state.step) {
            PlacementStep.intro => _IntroView(
              previousRecord: savedRecord,
              onStart: () => controller.startAssessment(words),
              onSkip: _handleClose,
            ),
            PlacementStep.vocabulary => _VocabularyStepView(
              state: state,
              onSelectOption: controller.selectOption,
              onBack: controller.previousQuestion,
              onNext: controller.nextQuestionOrSpeaking,
            ),
            PlacementStep.speaking => _SpeakingStepView(
              state: state,
              onPlayTts: controller.playSampleTts,
              onStartListening: controller.startSpeakingCheck,
              onStopListening: controller.stopSpeakingCheck,
              onSkip: controller.skipSpeakingAndShowResult,
              onContinue: controller.continueFromSpeakingToResult,
            ),
            PlacementStep.result => _ResultView(
              state: state,
              onSelectLevel: controller.selectLevel,
              onContinueToGoals: controller.openGoalSetup,
              onRestart: controller.reset,
            ),
            PlacementStep.goals => _GoalsView(
              state: state,
              onSelectLevel: controller.selectLevel,
              onSelectCommitment: controller.selectCommitment,
              onOpenAccent: () => context.push(AppRoutes.speakingAccent),
              onConfirm: () async {
                final ok = await controller.confirmAndPersist();
                if (ok && context.mounted) {
                  context.go(AppRoutes.today);
                }
              },
            ),
          },
        ),
      ),
    );
  }
}

class _IntroView extends StatelessWidget {
  const _IntroView({
    this.previousRecord,
    required this.onStart,
    required this.onSkip,
  });

  final PlacementAssessmentRecord? previousRecord;
  final VoidCallback onStart;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final previous = previousRecord;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.pageHorizontal),
      children: [
        const SizedBox(height: AppSpacing.md),
        Text('Find your starting level', style: textTheme.headlineMedium),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Answer 9 short vocabulary questions (about 3 minutes) and try an optional speaking check to set your level and daily learning goals.',
          style: textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
        ),
        if (previous != null) ...[
          const SizedBox(height: AppSpacing.md),
          LexivoraCard(
            backgroundColor: AppColors.primaryTint,
            borderColor: AppColors.primary,
            padding: const EdgeInsets.all(AppSpacing.sm + 4),
            child: Text(
              'Last check: ${previous.confirmedLevel.label} '
              '(${previous.vocabularyScore}/${previous.vocabularyTotal}). '
              'You can retake this check anytime.',
              style: textTheme.bodySmall?.copyWith(color: AppColors.primary),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        LexivoraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _BulletLine(
                icon: Icons.quiz_outlined,
                title: '9 vocabulary questions',
                subtitle: '3 Beginner, 3 Intermediate, and 3 Advanced words.',
              ),
              const SizedBox(height: AppSpacing.md),
              const Divider(),
              const SizedBox(height: AppSpacing.md),
              _BulletLine(
                icon: Icons.mic_none_rounded,
                title: 'Optional speaking readiness check',
                subtitle: 'Tests microphone transcription only. You can skip it anytime — it does not score pronunciation.',
              ),
              const SizedBox(height: AppSpacing.md),
              const Divider(),
              const SizedBox(height: AppSpacing.md),
              _BulletLine(
                icon: Icons.flag_outlined,
                title: 'Your choice always wins',
                subtitle: 'Accept the recommended level or pick another one before saving.',
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        LexivoraPrimaryButton(
          label: 'Start placement check',
          onPressed: onStart,
        ),
        const SizedBox(height: AppSpacing.sm),
        LexivoraSecondaryButton(label: 'Skip for now', onPressed: onSkip),
      ],
    );
  }
}

class _BulletLine extends StatelessWidget {
  const _BulletLine({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 22, color: AppColors.primary),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: textTheme.titleSmall),
              const SizedBox(height: 2),
              Text(subtitle, style: textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}

class _VocabularyStepView extends StatelessWidget {
  const _VocabularyStepView({
    required this.state,
    required this.onSelectOption,
    required this.onBack,
    required this.onNext,
  });

  final PlacementSessionState state;
  final ValueChanged<String> onSelectOption;
  final VoidCallback onBack;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final question = state.currentQuestion;
    final textTheme = Theme.of(context).textTheme;

    if (question == null) {
      return AppEmptyView(
        title: 'No placement questions available',
        message: 'You can choose your learning level manually instead.',
        actionLabel: 'Continue',
        onAction: onNext,
      );
    }

    final selectedOptionId = state.currentSelectedOptionId;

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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xxs,
                  children: [
                    Text(
                      'Question ${state.currentIndex + 1} of ${state.totalQuestions}',
                      style: textTheme.labelMedium,
                    ),
                    Text(
                      '${state.answeredCount} answered',
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              LexivoraProgressBar(
                value: state.vocabularyProgress,
                height: 6,
                fillColor: AppColors.primary,
                semanticLabel:
                    'Placement progress: ${state.answeredCount} of ${state.totalQuestions} answered',
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageHorizontal,
              AppSpacing.sm,
              AppSpacing.pageHorizontal,
              AppSpacing.lg,
            ),
            children: [
              LexivoraCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      question.word.partOfSpeech,
                      style: textTheme.labelSmall?.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(question.word.word, style: textTheme.displayMedium),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Choose the closest meaning. Answers are reviewed together at the end.',
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              for (final option in question.options) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: LexivoraCard(
                    onTap: () => onSelectOption(option.id),
                    padding: const EdgeInsets.all(AppSpacing.md),
                    backgroundColor: selectedOptionId == option.id
                        ? AppColors.primaryTint
                        : AppColors.surface,
                    borderColor: selectedOptionId == option.id
                        ? AppColors.primary
                        : AppColors.border,
                    semanticLabel:
                        '${option.label}${selectedOptionId == option.id ? ', selected' : ''}',
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(option.label, style: textTheme.bodyLarge),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Icon(
                          selectedOptionId == option.id
                              ? Icons.check_circle_rounded
                              : Icons.circle_outlined,
                          size: 22,
                          color: selectedOptionId == option.id
                              ? AppColors.primary
                              : AppColors.borderStrong,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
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
          child: Row(
            children: [
              Expanded(
                child: LexivoraSecondaryButton(
                  label: 'Back',
                  onPressed: onBack,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: LexivoraPrimaryButton(
                  label: state.isLastQuestion ? 'Continue' : 'Next',
                  onPressed: selectedOptionId == null ? null : onNext,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SpeakingStepView extends StatelessWidget {
  const _SpeakingStepView({
    required this.state,
    required this.onPlayTts,
    required this.onStartListening,
    required this.onStopListening,
    required this.onSkip,
    required this.onContinue,
  });

  final PlacementSessionState state;
  final VoidCallback onPlayTts;
  final VoidCallback onStartListening;
  final VoidCallback onStopListening;
  final VoidCallback onSkip;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final hasTranscript = state.speakingTranscript.trim().isNotEmpty;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.pageHorizontal),
      children: [
        Text(
          'Optional speaking readiness check',
          style: textTheme.headlineMedium,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Try reading the short sentence below to confirm your microphone works. Speech-to-text shows a transcript only — it does not score pronunciation, accent, fluency, stress, or confidence.',
          style: textTheme.bodyMedium,
        ),
        const SizedBox(height: AppSpacing.lg),
        LexivoraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Sample sentence', style: textTheme.labelSmall),
              const SizedBox(height: AppSpacing.xs),
              Text(
                PlacementSessionState.speakingSamplePhrase,
                style: textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  OutlinedButton.icon(
                    onPressed: onPlayTts,
                    icon: Icon(
                      state.isTtsPlaying
                          ? Icons.stop_rounded
                          : Icons.volume_up_outlined,
                    ),
                    label: Text(state.isTtsPlaying ? 'Playing…' : 'Listen'),
                  ),
                  FilledButton.icon(
                    onPressed: state.isListening
                        ? onStopListening
                        : onStartListening,
                    icon: Icon(
                      state.isListening
                          ? Icons.stop_rounded
                          : Icons.mic_none_rounded,
                    ),
                    label: Text(
                      state.isListening ? 'Stop listening' : 'Try speaking',
                    ),
                  ),
                ],
              ),
              if (hasTranscript) ...[
                const SizedBox(height: AppSpacing.md),
                const Divider(),
                const SizedBox(height: AppSpacing.sm),
                Text('Recognized transcript', style: textTheme.labelSmall),
                const SizedBox(height: AppSpacing.xs),
                Text(state.speakingTranscript, style: textTheme.bodyLarge),
              ],
              if (state.speakingMessage != null) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  state.speakingMessage!,
                  style: textTheme.bodySmall?.copyWith(color: AppColors.error),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        if (hasTranscript)
          LexivoraPrimaryButton(
            label: 'See placement result',
            onPressed: onContinue,
          )
        else
          LexivoraPrimaryButton(
            label: 'Skip speaking check',
            onPressed: onSkip,
          ),
        if (hasTranscript) ...[
          const SizedBox(height: AppSpacing.sm),
          LexivoraSecondaryButton(
            label: 'Skip speaking check',
            onPressed: onSkip,
          ),
        ],
      ],
    );
  }
}

class _ResultView extends StatelessWidget {
  const _ResultView({
    required this.state,
    required this.onSelectLevel,
    required this.onContinueToGoals,
    required this.onRestart,
  });

  final PlacementSessionState state;
  final ValueChanged<LearningLevel> onSelectLevel;
  final VoidCallback onContinueToGoals;
  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context) {
    final rec = state.recommendation;
    final textTheme = Theme.of(context).textTheme;
    if (rec == null) {
      return AppErrorView(
        message: 'Could not calculate your placement result.',
        retryLabel: 'Start again',
        onRetry: onRestart,
      );
    }

    final selected = state.selectedLevel ?? rec.recommendedLevel;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.pageHorizontal),
      children: [
        LexivoraCard(
          backgroundColor: AppColors.primary,
          borderColor: AppColors.primary,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Recommended level',
                style: textTheme.labelMedium?.copyWith(color: AppColors.accent),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                rec.recommendedLevel.label,
                style: textTheme.displayMedium?.copyWith(
                  color: AppColors.surface,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                rec.explanation,
                style: textTheme.bodyMedium?.copyWith(color: AppColors.surface),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        LexivoraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Vocabulary breakdown', style: textTheme.titleSmall),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.lg,
                runSpacing: AppSpacing.sm,
                children: [
                  _ScoreChip(label: 'Beginner', score: rec.beginner),
                  _ScoreChip(label: 'Intermediate', score: rec.intermediate),
                  _ScoreChip(label: 'Advanced', score: rec.advanced),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Speaking check: ${_speakingStatusLabel(state.speakingStatus)}',
                style: textTheme.bodySmall,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text('Confirm your learning level', style: textTheme.titleMedium),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Accept the recommendation or choose a different starting level.',
          style: textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final level in LearningLevel.values) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: LexivoraCard(
              onTap: () => onSelectLevel(level),
              padding: const EdgeInsets.all(AppSpacing.md),
              backgroundColor: selected == level
                  ? AppColors.primaryTint
                  : AppColors.surface,
              borderColor: selected == level
                  ? AppColors.primary
                  : AppColors.border,
              semanticLabel:
                  '${level.label}${selected == level ? ', selected' : ''}',
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(level.label, style: textTheme.titleSmall),
                        const SizedBox(height: 2),
                        Text(level.description, style: textTheme.bodySmall),
                      ],
                    ),
                  ),
                  Icon(
                    selected == level
                        ? Icons.check_circle_rounded
                        : Icons.circle_outlined,
                    size: 22,
                    color: selected == level
                        ? AppColors.primary
                        : AppColors.borderStrong,
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        LexivoraPrimaryButton(
          label: 'Continue to learning goals',
          onPressed: onContinueToGoals,
        ),
      ],
    );
  }

  static String _speakingStatusLabel(SpeakingCheckStatus status) {
    return switch (status) {
      SpeakingCheckStatus.completed =>
        'Transcript captured (no pronunciation score)',
      SpeakingCheckStatus.skipped => 'Skipped',
      SpeakingCheckStatus.permissionDenied => 'Microphone permission denied',
      SpeakingCheckStatus.unavailable => 'Speech recognition unavailable',
      SpeakingCheckStatus.notAttempted => 'Not attempted',
    };
  }
}

class _ScoreChip extends StatelessWidget {
  const _ScoreChip({required this.label, required this.score});

  final String label;
  final DifficultyScore score;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: textTheme.bodySmall),
        Text(
          '${score.correct}/${score.total}',
          style: textTheme.titleMedium?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _GoalsView extends ConsumerWidget {
  const _GoalsView({
    required this.state,
    required this.onSelectLevel,
    required this.onSelectCommitment,
    required this.onOpenAccent,
    required this.onConfirm,
  });

  final PlacementSessionState state;
  final ValueChanged<LearningLevel> onSelectLevel;
  final ValueChanged<DailyCommitment> onSelectCommitment;
  final VoidCallback onOpenAccent;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accentState = ref.watch(accentSelectionProvider).asData?.value;
    final selectedLevel =
        state.selectedLevel ??
        state.recommendation?.recommendedLevel ??
        LearningLevel.defaultFallback;
    final textTheme = Theme.of(context).textTheme;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.pageHorizontal),
      children: [
        Text('Confirm your learning goals', style: textTheme.headlineMedium),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Review your daily plan before starting. You can update these anytime in Practice.',
          style: textTheme.bodyMedium,
        ),
        const SizedBox(height: AppSpacing.lg),
        LexivoraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Daily vocabulary target', style: textTheme.titleSmall),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '${DailySession.targetWordCount} words per day',
                style: textTheme.bodyLarge?.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              const Divider(),
              const SizedBox(height: AppSpacing.md),
              Text('Selected learning level', style: textTheme.titleSmall),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final level in LearningLevel.values)
                    ChoiceChip(
                      label: Text(level.label),
                      selected: selectedLevel == level,
                      onSelected: (_) => onSelectLevel(level),
                      selectedColor: AppColors.primaryTint,
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              const Divider(),
              const SizedBox(height: AppSpacing.md),
              Text('Daily time commitment', style: textTheme.titleSmall),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final commitment in DailyCommitment.values)
                    ChoiceChip(
                      label: Text(commitment.label),
                      selected: state.dailyCommitment == commitment,
                      onSelected: (_) => onSelectCommitment(commitment),
                      selectedColor: AppColors.primaryTint,
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        LexivoraCard(
          onTap: onOpenAccent,
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Pronunciation accent', style: textTheme.titleSmall),
                    const SizedBox(height: 2),
                    Text(
                      accentState?.summaryLabel ??
                          'Tap to choose an available device voice',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textMuted,
              ),
            ],
          ),
        ),
        if (state.errorMessage != null) ...[
          const SizedBox(height: AppSpacing.md),
          Text(
            state.errorMessage!,
            style: textTheme.bodySmall?.copyWith(color: AppColors.error),
          ),
        ],
        const SizedBox(height: AppSpacing.xl),
        LexivoraPrimaryButton(
          label: 'Save goals & continue',
          isLoading: state.isSubmitting,
          onPressed: state.isSubmitting ? null : onConfirm,
        ),
      ],
    );
  }
}
