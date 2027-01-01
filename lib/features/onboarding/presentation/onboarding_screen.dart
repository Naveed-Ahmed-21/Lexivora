import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/lexivora_button.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/lexivora_logo.dart';
import '../../../core/widgets/lexivora_progress_indicator.dart';
import '../../../core/widgets/lexivora_text_field.dart';
import '../../../core/widgets/responsive_page.dart';
import '../application/onboarding_controller.dart';
import '../domain/onboarding_state.dart';

/// Three-step onboarding foundation screen introducing Lexivora's learning loop.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  late final TextEditingController _nameController;

  @override
  void initState() {
    super.initState();
    final initialName = ref.read(onboardingControllerProvider).displayName;
    _nameController = TextEditingController(text: initialName);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _handleContinue() async {
    final controller = ref.read(onboardingControllerProvider.notifier);
    final state = ref.read(onboardingControllerProvider);

    if (!state.isLastStep) {
      controller.nextStep();
      return;
    }

    final completed = await controller.completeOnboarding();
    if (completed && mounted) {
      context.go(AppRoutes.today);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(onboardingControllerProvider);
    final controller = ref.read(onboardingControllerProvider.notifier);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: ResponsivePage(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageHorizontal,
                AppSpacing.sm,
                AppSpacing.pageHorizontal,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  if (!state.isFirstStep)
                    IconButton(
                      onPressed: controller.previousStep,
                      tooltip: 'Back',
                      icon: const Icon(
                        Icons.arrow_back_rounded,
                        color: AppColors.textPrimary,
                      ),
                    )
                  else
                    const Padding(
                      padding: EdgeInsets.all(AppSpacing.xs),
                      child: LexivoraMark(size: 32),
                    ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: LexivoraProgressBar(
                      value: state.progress,
                      height: 6,
                      fillColor: AppColors.primary,
                      semanticLabel:
                          'Onboarding step ${state.currentStep + 1} of ${OnboardingState.totalSteps}',
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  if (!state.isLastStep)
                    TextButton(
                      onPressed: controller.skipToPersonalization,
                      child: const Text('Skip'),
                    )
                  else
                    const SizedBox(width: AppSpacing.minTouchTarget),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.pageHorizontal,
                  vertical: AppSpacing.lg,
                ),
                child: AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : AppMotion.normal,
                  switchInCurve: AppMotion.curve,
                  switchOutCurve: AppMotion.curve,
                  child: switch (state.currentStep) {
                    0 => const _DailyRhythmStep(key: ValueKey('step_0')),
                    1 => const _PracticeLoopStep(key: ValueKey('step_1')),
                    _ => _PersonalizationStep(
                      key: const ValueKey('step_2'),
                      nameController: _nameController,
                      state: state,
                      onNameChanged: controller.updateDisplayName,
                      onFocusSelected: controller.selectFocus,
                    ),
                  },
                ),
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
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Step ${state.currentStep + 1} of ${OnboardingState.totalSteps}',
                    style: textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  LexivoraPrimaryButton(
                    label: state.isLastStep ? 'Get started' : 'Continue',
                    onPressed: _handleContinue,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DailyRhythmStep extends StatelessWidget {
  const _DailyRhythmStep({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Ten words a day, built to stick',
          style: textTheme.headlineMedium,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Short, focused daily sessions help you learn practical English without overwhelming lists.',
          style: textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.xl),
        // Editorial specimen card illustrating a single word entry layout.
        LexivoraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'verb',
                    style: textTheme.labelMedium?.copyWith(
                      color: AppColors.primary,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xs,
                    ),
                    decoration: const BoxDecoration(
                      color: AppColors.accent,
                      borderRadius: AppRadii.pillBorder,
                    ),
                    child: Text(
                      'Sample word',
                      style: textTheme.labelSmall?.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text('articulate', style: textTheme.displayMedium),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'ar-TIK-yuh-layt',
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              const Divider(),
              const SizedBox(height: AppSpacing.md),
              Text(
                'To express an idea clearly and effectively.',
                style: textTheme.bodyLarge,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                '“She can articulate her ideas clearly.”',
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PracticeLoopStep extends StatelessWidget {
  const _PracticeLoopStep({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Hear, recall, and speak', style: textTheme.headlineMedium),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Each session pairs clear explanations with active practice so new words stay ready when you need them.',
          style: textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.xl),
        const _LoopRow(
          icon: Icons.volume_up_outlined,
          title: 'Spoken pronunciation',
          description: 'Listen using device text-to-speech playback.',
        ),
        const Divider(),
        const _LoopRow(
          icon: Icons.style_outlined,
          title: 'Flashcards and daily quiz',
          description: 'Test recall with quick checks and real scores.',
        ),
        const Divider(),
        const _LoopRow(
          icon: Icons.mic_none_outlined,
          title: 'Speaking practice',
          description: 'Record aloud and view speech-to-text transcripts where supported.',
        ),
      ],
    );
  }
}

class _LoopRow extends StatelessWidget {
  const _LoopRow({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              color: AppColors.surface,
              borderRadius: AppRadii.controlBorder,
              border: Border.fromBorderSide(
                BorderSide(color: AppColors.border),
              ),
            ),
            child: Icon(icon, size: 20, color: AppColors.primary),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: textTheme.titleSmall),
                const SizedBox(height: AppSpacing.xs),
                Text(description, style: textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PersonalizationStep extends StatelessWidget {
  const _PersonalizationStep({
    super.key,
    required this.nameController,
    required this.state,
    required this.onNameChanged,
    required this.onFocusSelected,
  });

  final TextEditingController nameController;
  final OnboardingState state;
  final ValueChanged<String> onNameChanged;
  final ValueChanged<LearningFocus> onFocusSelected;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Set your starting focus', style: textTheme.headlineMedium),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Tell us what matters most right now. You can update this later.',
          style: textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.lg),
        LexivoraTextField(
          label: 'Display name (optional)',
          controller: nameController,
          hintText: 'Your first name',
          errorText: state.nameError,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          maxLength: 40,
          onChanged: onNameChanged,
        ),
        const SizedBox(height: AppSpacing.lg),
        Text('Primary focus', style: textTheme.titleSmall),
        const SizedBox(height: AppSpacing.sm),
        ...LearningFocus.values.map(
          (focus) => Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: _FocusOptionCard(
              focus: focus,
              selected: state.focus == focus,
              onTap: () => onFocusSelected(focus),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        LexivoraCard(
          onTap: () => context.push(AppRoutes.placementAssessment),
          padding: const EdgeInsets.all(AppSpacing.md),
          semanticLabel: 'Optional placement check. Take a short 3-minute check to find your starting level.',
          child: Row(
            children: [
              const Icon(
                Icons.quiz_outlined,
                size: 20,
                color: AppColors.primary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Take placement check (optional)',
                      style: textTheme.titleSmall?.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '9 quick words to recommend Beginner, Intermediate, or Advanced.',
                      style: textTheme.bodySmall,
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
      ],
    );
  }
}

class _FocusOptionCard extends StatelessWidget {
  const _FocusOptionCard({
    required this.focus,
    required this.selected,
    required this.onTap,
  });

  final LearningFocus focus;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return LexivoraCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      backgroundColor: selected ? AppColors.primaryTint : AppColors.surface,
      borderColor: selected ? AppColors.primary : AppColors.border,
      semanticLabel: '${focus.label}${selected ? ', selected' : ''}',
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  focus.label,
                  style: textTheme.titleSmall?.copyWith(
                    color: selected ? AppColors.primary : AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(focus.description, style: textTheme.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Icon(
            selected ? Icons.check_circle_rounded : Icons.circle_outlined,
            size: 22,
            color: selected ? AppColors.primary : AppColors.borderStrong,
          ),
        ],
      ),
    );
  }
}
