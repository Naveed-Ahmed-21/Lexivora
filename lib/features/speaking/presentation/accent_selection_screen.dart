import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/services/english_accent.dart';
import '../../../core/services/tts_service.dart';
import '../../../core/services/tts_voice_option.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/state_views.dart';
import '../../../shared/providers/app_providers.dart';
import '../application/accent_controller.dart';
import '../application/tts_voice_controller.dart';

/// Allows learners to select from English TTS accents (`en-IN`, `en-GB`,
/// `en-US`) and up to three real device **Speaking Voices** with live preview
/// playback. Unavailable options are shown honestly.
class AccentSelectionScreen extends ConsumerStatefulWidget {
  const AccentSelectionScreen({super.key});

  @override
  ConsumerState<AccentSelectionScreen> createState() =>
      _AccentSelectionScreenState();
}

class _AccentSelectionScreenState extends ConsumerState<AccentSelectionScreen> {
  late final TtsService _ttsService;

  @override
  void initState() {
    super.initState();
    _ttsService = ref.read(ttsServiceProvider);
  }

  @override
  void dispose() {
    unawaited(_ttsService.stop());
    super.dispose();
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
    final accentAsync = ref.watch(accentSelectionProvider);
    final voiceAsync = ref.watch(ttsVoiceSelectionProvider);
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
                          ? () async {
                              final applied = await ref
                                  .read(accentSelectionProvider.notifier)
                                  .selectAccent(accent);
                              if (!applied || !context.mounted) return;
                              ScaffoldMessenger.of(context)
                                ..hideCurrentSnackBar()
                                ..showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Pronunciation accent set to ${accent.label}.',
                                    ),
                                  ),
                                );
                            }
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
              const SizedBox(height: AppSpacing.lg),
              const SectionHeader(
                title: 'Speaking Voice',
                subtitle: 'Detected from your device text-to-speech engine',
              ),
              const SizedBox(height: AppSpacing.sm),
              voiceAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                  child: AppLoadingView(message: 'Loading available voices'),
                ),
                error: (_, _) => LexivoraCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Text(
                    'Could not list device voices right now. Standard English playback remains available.',
                    style: textTheme.bodySmall,
                  ),
                ),
                data: (voiceState) => _SpeakingVoiceSection(
                  voiceState: voiceState,
                  onSelect: (voice) async {
                    await ref
                        .read(ttsVoiceSelectionProvider.notifier)
                        .selectVoice(voice);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          content: Text(
                            'Speaking voice set to ${voice.displayLabel}.',
                          ),
                        ),
                      );
                  },
                  onTogglePreview: (voice) => ref
                      .read(ttsVoiceSelectionProvider.notifier)
                      .togglePreview(voice),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Voices are generated by your device text-to-speech engine, not '
                'human-recorded dictionary clips. Voice names come from your '
                'device engine and do not guarantee gender or studio quality. '
                'Your accent is never guessed from your location. This setting '
                'changes text-to-speech playback only — it does not change your '
                'device’s speech recognition language.',
                style: textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SpeakingVoiceSection extends StatelessWidget {
  const _SpeakingVoiceSection({
    required this.voiceState,
    required this.onSelect,
    required this.onTogglePreview,
  });

  final TtsVoiceSelectionState voiceState;
  final ValueChanged<TtsVoiceOption> onSelect;
  final ValueChanged<TtsVoiceOption> onTogglePreview;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    if (voiceState.options.isEmpty) {
      return LexivoraCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Text(
          'Your device did not expose selectable English voice variants. '
          'Articulation will use the default voice for your selected accent.',
          style: textTheme.bodySmall,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (voiceState.usedFallback && voiceState.savedVoiceName != null) ...[
          LexivoraCard(
            backgroundColor: AppColors.surfaceMuted,
            padding: const EdgeInsets.all(AppSpacing.sm + 4),
            child: Text(
              'Your previously saved voice (${voiceState.savedVoiceName}) is '
              'unavailable on this device. Using a supported fallback voice.',
              style: textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (voiceState.errorMessage != null) ...[
          LexivoraCard(
            backgroundColor: AppColors.errorTint,
            borderColor: AppColors.error,
            padding: const EdgeInsets.all(AppSpacing.sm + 4),
            child: Text(
              voiceState.errorMessage!,
              style: textTheme.bodySmall?.copyWith(color: AppColors.error),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        for (final voice in voiceState.options) ...[
          _VoiceOptionCard(
            voice: voice,
            isSelected: voiceState.effectiveVoice == voice,
            isPreviewing: voiceState.previewingVoiceName == voice.name,
            onSelect: () => onSelect(voice),
            onTogglePreview: () => onTogglePreview(voice),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ],
    );
  }
}

class _VoiceOptionCard extends StatelessWidget {
  const _VoiceOptionCard({
    required this.voice,
    required this.isSelected,
    required this.isPreviewing,
    required this.onSelect,
    required this.onTogglePreview,
  });

  final TtsVoiceOption voice;
  final bool isSelected;
  final bool isPreviewing;
  final VoidCallback onSelect;
  final VoidCallback onTogglePreview;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return LexivoraCard(
      onTap: onSelect,
      padding: const EdgeInsets.all(AppSpacing.md),
      backgroundColor: isSelected ? AppColors.primaryTint : AppColors.surface,
      borderColor: isSelected ? AppColors.primary : AppColors.border,
      semanticLabel:
          '${voice.displayLabel}, ${voice.engineIdentifier}${isSelected ? ', selected' : ''}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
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
                          voice.displayLabel,
                          style: textTheme.titleSmall?.copyWith(
                            color: isSelected
                                ? AppColors.primary
                                : AppColors.textPrimary,
                          ),
                        ),
                        if (isSelected)
                          _Badge(
                            label: 'Selected',
                            background: AppColors.primary,
                            foreground: AppColors.surface,
                            textTheme: textTheme,
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(voice.engineIdentifier, style: textTheme.bodySmall),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Icon(
                isSelected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: isSelected ? AppColors.primary : AppColors.textMuted,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton.icon(
            onPressed: onTogglePreview,
            icon: Icon(
              isPreviewing ? Icons.stop_rounded : Icons.volume_up_outlined,
              size: 18,
            ),
            label: Text(isPreviewing ? 'Stop preview' : 'Preview voice'),
          ),
        ],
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
