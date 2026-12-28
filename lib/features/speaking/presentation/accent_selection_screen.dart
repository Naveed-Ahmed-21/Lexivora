import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/services/english_accent.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/state_views.dart';
import '../application/accent_controller.dart';

/// Allows learners to select from English TTS accents actually available on
/// their device (`en-IN`, `en-GB`, `en-US`). Unavailable accents are shown
/// honestly as disabled and cannot be selected.
class AccentSelectionScreen extends ConsumerWidget {
  const AccentSelectionScreen({super.key});

  void _handleBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.speaking);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accentAsync = ref.watch(accentSelectionProvider);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => _handleBack(context),
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('Pronunciation accent'),
      ),
      body: ResponsivePage(
        safeTop: false,
        padding: EdgeInsets.zero,
        child: accentAsync.when(
          loading: () =>
              const AppLoadingView(message: 'Checking installed device voices'),
          error: (_, _) => AppErrorView(
            message: 'Could not check available device voices right now.',
            onRetry: () => ref
                .read(accentSelectionProvider.notifier)
                .refreshAvailableAccents(),
          ),
          data: (accentState) => ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageHorizontal,
              AppSpacing.md,
              AppSpacing.pageHorizontal,
              AppSpacing.xl,
            ),
            children: [
              Text(
                'Choose an installed English voice for device text-to-speech playback.',
                style: textTheme.bodyLarge?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                accentState.availableAccents.isEmpty
                    ? 'No supported English voice locales were detected on this platform. Playback will try the system default English voice.'
                    : accentState.usedFallback &&
                          accentState.preferredAccent != null
                    ? 'Your saved preference (${accentState.preferredAccent!.label}) is unavailable on this device. Using ${accentState.summaryLabel}.'
                    : 'Current voice: ${accentState.summaryLabel}. Changes apply immediately without restarting the app.',
                style: textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.lg),
              ...EnglishAccent.values.map((accent) {
                final available = accentState.isAvailable(accent);
                final isEffective = accentState.effectiveAccent == accent;
                final isSaved = accentState.preferredAccent == accent;

                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Opacity(
                    opacity: available ? 1.0 : 0.65,
                    child: LexivoraCard(
                      onTap: available
                          ? () => ref
                                .read(accentSelectionProvider.notifier)
                                .selectAccent(accent)
                          : null,
                      padding: const EdgeInsets.all(AppSpacing.md),
                      backgroundColor: isEffective && available
                          ? AppColors.primaryTint
                          : AppColors.surface,
                      borderColor: isEffective && available
                          ? AppColors.primary
                          : AppColors.border,
                      semanticLabel: available
                          ? '${accent.label}, ${accent.localeTag}${isEffective ? ', active' : ''}'
                          : '${accent.label}, unavailable on this device',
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
                                      accent.label,
                                      style: textTheme.titleSmall?.copyWith(
                                        color: isEffective && available
                                            ? AppColors.primary
                                            : AppColors.textPrimary,
                                      ),
                                    ),
                                    if (!available)
                                      _Badge(
                                        label: 'Unavailable',
                                        background: AppColors.surfaceMuted,
                                        foreground: AppColors.textMuted,
                                        textTheme: textTheme,
                                      )
                                    else if (isEffective)
                                      _Badge(
                                        label: isSaved ? 'Selected' : 'Active',
                                        background: AppColors.primary,
                                        foreground: AppColors.surface,
                                        textTheme: textTheme,
                                      ),
                                  ],
                                ),
                                const SizedBox(height: AppSpacing.xs),
                                Text(
                                  available
                                      ? accent.description
                                      : 'Not available on this device. Install the ${accent.localeTag} voice in system settings to enable it.',
                                  style: textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Icon(
                            !available
                                ? Icons.block_rounded
                                : isEffective
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked_rounded,
                            color: !available
                                ? AppColors.textMuted
                                : isEffective
                                ? AppColors.primary
                                : AppColors.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Voices are generated by your device text-to-speech engine, not '
                'human-recorded dictionary clips. Your accent is never guessed '
                'from your location.',
                style: textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.label,
    required this.background,
    required this.foreground,
    required this.textTheme,
  });

  final String label;
  final Color background;
  final Color foreground;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: AppRadii.pillBorder,
      ),
      child: Text(
        label,
        style: textTheme.labelSmall?.copyWith(color: foreground),
      ),
    );
  }
}
