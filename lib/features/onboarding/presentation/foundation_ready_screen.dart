import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/lexivora_button.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/lexivora_logo.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/section_header.dart';
import '../application/onboarding_controller.dart';

/// Task 01 landing destination confirming onboarding navigation works.
///
/// Daily vocabulary, authentication, flashcards, quizzes, and speaking practice
/// are intentionally deferred to subsequent milestones.
class FoundationReadyScreen extends ConsumerWidget {
  const FoundationReadyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onboarding = ref.watch(onboardingControllerProvider);
    final textTheme = Theme.of(context).textTheme;
    final greeting = onboarding.displayName.isEmpty
        ? 'Foundation ready'
        : 'Ready, ${onboarding.displayName}';

    return Scaffold(
      backgroundColor: AppColors.background,
      body: ResponsivePage(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pageHorizontal,
                  AppSpacing.lg,
                  AppSpacing.pageHorizontal,
                  AppSpacing.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        LexivoraMark(size: 36),
                        SizedBox(width: AppSpacing.sm),
                        Text(
                          'Lexivora',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    Text(greeting, style: textTheme.headlineMedium),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'The app foundation, design system, and onboarding flow are in place.',
                      style: textTheme.bodyLarge?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    LexivoraCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SectionHeader(
                            title: 'Selected preferences',
                            subtitle: 'Stored in memory for Task 01',
                          ),
                          const SizedBox(height: AppSpacing.md),
                          const Divider(),
                          const SizedBox(height: AppSpacing.md),
                          const _PreferenceRow(
                            label: 'Daily target',
                            value: '10 words per day',
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          _PreferenceRow(
                            label: 'Primary focus',
                            value: onboarding.focus.label,
                          ),
                          if (onboarding.displayName.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.sm),
                            _PreferenceRow(
                              label: 'Display name',
                              value: onboarding.displayName,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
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
              child: LexivoraSecondaryButton(
                label: 'Replay onboarding',
                onPressed: () {
                  ref.read(onboardingControllerProvider.notifier).reset();
                  context.go(AppRoutes.onboarding);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PreferenceRow extends StatelessWidget {
  const _PreferenceRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(child: Text(label, style: textTheme.bodyMedium)),
        const SizedBox(width: AppSpacing.md),
        Flexible(
          child: Text(
            value,
            style: textTheme.titleSmall,
            textAlign: TextAlign.end,
          ),
        ),
      ],
    );
  }
}
