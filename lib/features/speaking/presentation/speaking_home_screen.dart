import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/state_views.dart';
import '../../ai_backend/application/ai_backend_providers.dart';
import '../../ai_backend/domain/ai_models.dart';
import '../../auth/application/auth_providers.dart';
import '../../practice/application/learning_level_controller.dart';
import '../../vocabulary/application/vocabulary_providers.dart';
import '../application/accent_controller.dart';
import '../application/speaking_providers.dart';
import '../data/conversation_prompts.dart';
import '../data/structured_speaking_exercises.dart';
import '../domain/speaking_models.dart';
import '../domain/structured_speaking_mode.dart';

/// Speaking Practice Home displaying summary metrics, the three practice
/// categories, quick start action, and recent persisted speaking activity.
class SpeakingHomeScreen extends ConsumerWidget {
  const SpeakingHomeScreen({super.key});

  void _handleBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.practice);
    }
  }

  Future<void> _quickStart(BuildContext context, WidgetRef ref) async {
    try {
      final words = await ref.read(allPublishedWordsProvider.future);
      if (!context.mounted) return;
      final level = ref.read(learningLevelProvider).level;
      await ref
          .read(speakingSessionProvider.notifier)
          .startSession(
            type: SpeakingExerciseType.wordPronunciation,
            words: words,
            preferredLevel: level,
          );
      if (!context.mounted) return;
      context.push(AppRoutes.speakingSession);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Could not load vocabulary to start speaking practice. Please try again.',
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attemptsAsync = ref.watch(speakingAttemptsProvider);
    final statsAsync = ref.watch(speakingStatsProvider);
    final accentAsync = ref.watch(accentSelectionProvider);
    final aiSettings = ref.watch(aiSettingsProvider);
    final isSignedIn = ref.watch(
      authControllerProvider.select((s) => s.isSignedIn),
    );
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => _handleBack(context),
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('Speaking Practice'),
      ),
      body: ResponsivePage(
        safeTop: false,
        padding: EdgeInsets.zero,
        child: attemptsAsync.when(
          loading: () =>
              const AppLoadingView(message: 'Loading speaking practice'),
          error: (error, _) {
            final message = error is AppFailure
                ? error.message
                : 'We could not load your speaking history. Please try again.';
            return AppErrorView(
              message: message,
              onRetry: () {
                ref.invalidate(speakingAttemptsProvider);
                ref.invalidate(speakingStatsProvider);
              },
            );
          },
          data: (attempts) {
            final stats = statsAsync.asData?.value ?? SpeakingStats.empty;
            final recent = attempts.take(4).toList();

            return RefreshIndicator(
              color: AppColors.primary,
              onRefresh: () async {
                ref.invalidate(speakingAttemptsProvider);
                await ref.read(speakingAttemptsProvider.future);
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pageHorizontal,
                  AppSpacing.sm,
                  AppSpacing.pageHorizontal,
                  AppSpacing.xl,
                ),
                children: [
                  Text(
                    'Practice saying words, sentences, and everyday responses aloud.',
                    style: textTheme.bodyMedium,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _SpeakingOverviewCard(
                    stats: stats,
                    onStartPractice: () => _quickStart(context, ref),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Speech-to-text shows a transcript for comparison. It does '
                    'not measure accent, fluency, or pronunciation scores.',
                    style: textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  LexivoraCard(
                    onTap: () => context.push(AppRoutes.speakingAccent),
                    padding: const EdgeInsets.all(AppSpacing.md),
                    semanticLabel:
                        'Pronunciation accent. ${accentAsync.asData?.value.summaryLabel ?? "Checking device voices"}',
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppColors.primaryTint,
                            borderRadius: AppRadii.controlBorder,
                          ),
                          child: const Icon(
                            Icons.record_voice_over_outlined,
                            color: AppColors.primary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Pronunciation accent',
                                style: textTheme.titleSmall,
                              ),
                              const SizedBox(height: AppSpacing.xxs),
                              Text(
                                accentAsync.when(
                                  data: (value) => value.summaryLabel,
                                  loading: () => 'Checking device voices…',
                                  error: (_, _) => 'Tap to retry voice check',
                                ),
                                style: textTheme.bodySmall?.copyWith(
                                  color: AppColors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.textMuted,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  const SectionHeader(title: 'Practice categories'),
                  const SizedBox(height: AppSpacing.sm),
                  _CategoryCard(
                    type: SpeakingExerciseType.wordPronunciation,
                    icon: Icons.record_voice_over_outlined,
                    meta: 'Uses your curated vocabulary library',
                    onTap: () => context.push(
                      AppRoutes.speakingExercisesPath(
                        SpeakingExerciseType.wordPronunciation.key,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _CategoryCard(
                    type: SpeakingExerciseType.sentenceSpeaking,
                    icon: Icons.notes_rounded,
                    meta: 'Uses verified example sentences',
                    onTap: () => context.push(
                      AppRoutes.speakingExercisesPath(
                        SpeakingExerciseType.sentenceSpeaking.key,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _CategoryCard(
                    type: SpeakingExerciseType.conversation,
                    icon: Icons.forum_outlined,
                    meta:
                        '${kConversationPrompts.length} everyday open-ended prompts',
                    onTap: () => context.push(
                      AppRoutes.speakingExercisesPath(
                        SpeakingExerciseType.conversation.key,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  SectionHeader(
                    title: 'AI conversation practice',
                    subtitle: switch (aiSettings.mode) {
                      AiConnectionMode.workerBackend =>
                        isSignedIn
                            ? 'Powered by Articulation AI — no API key needed'
                            : 'Powered by Articulation AI — sign in to start',
                      AiConnectionMode.byokGroq =>
                        'Connected with your optional Groq API key',
                      AiConnectionMode.disabled =>
                        'AI backend unavailable · Offline roleplays below',
                    },
                    trailing: TextButton(
                      onPressed: () => context.push(AppRoutes.aiSettings),
                      child: Text(
                        aiSettings.isAvailable ? 'Status' : 'Options',
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  for (final scenario in AiRoleplayScenario.values) ...[
                    _AiRoleplayCard(
                      scenario: scenario,
                      mode: aiSettings.mode,
                      isSignedIn: isSignedIn,
                      icon: switch (scenario) {
                        AiRoleplayScenario.everyday =>
                          Icons.chat_bubble_outline_rounded,
                        AiRoleplayScenario.interview => Icons.badge_outlined,
                        AiRoleplayScenario.meeting => Icons.groups_outlined,
                      },
                      onTap: () =>
                          context.push(AppRoutes.aiRoleplayPath(scenario.key)),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  const SectionHeader(
                    title: 'Structured speaking modes',
                    subtitle: 'Curated self-practice prompts (not AI roleplay)',
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  for (final mode in StructuredSpeakingMode.values) ...[
                    _StructuredModeCard(
                      mode: mode,
                      exerciseCount: structuredExercisesForMode(mode).length,
                      icon: switch (mode) {
                        StructuredSpeakingMode.dailyConversation =>
                          Icons.chat_bubble_outline_rounded,
                        StructuredSpeakingMode.interviewPractice =>
                          Icons.badge_outlined,
                        StructuredSpeakingMode.meetingPractice =>
                          Icons.groups_outlined,
                        StructuredSpeakingMode.oneMinuteSpeaking =>
                          Icons.timer_outlined,
                      },
                      onTap: () => context.push(
                        AppRoutes.speakingExercisesPath(mode.key),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  const SizedBox(height: AppSpacing.sm),
                  SectionHeader(
                    title: 'Recent activity',
                    subtitle: recent.isEmpty
                        ? null
                        : '${attempts.length} saved',
                    trailing: recent.isEmpty
                        ? null
                        : TextButton(
                            onPressed: () =>
                                context.push(AppRoutes.speakingHistory),
                            child: const Text('View all'),
                          ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (recent.isEmpty)
                    LexivoraCard(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'No speaking sessions yet',
                            style: textTheme.titleSmall,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Choose a category above to complete your first '
                            'speaking exercise and build your history.',
                            style: textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    )
                  else
                    ...recent.map(
                      (attempt) => Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: _RecentAttemptTile(
                          attempt: attempt,
                          onTap: () => context.push(AppRoutes.speakingHistory),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SpeakingOverviewCard extends StatelessWidget {
  const _SpeakingOverviewCard({
    required this.stats,
    required this.onStartPractice,
  });

  final SpeakingStats stats;
  final VoidCallback onStartPractice;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return LexivoraCard(
      backgroundColor: AppColors.primary,
      borderColor: AppColors.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.md,
            children: [
              _Metric(
                label: 'Sessions',
                value: '${stats.completedSessions}',
                textTheme: textTheme,
              ),
              _Metric(
                label: 'Attempts',
                value: '${stats.totalAttempts}',
                textTheme: textTheme,
              ),
              _Metric(
                label: 'Words practiced',
                value: '${stats.wordsPracticedCount}',
                textTheme: textTheme,
              ),
              if (stats.totalDurationMs > 0)
                _Metric(
                  label: 'Speaking time',
                  value: stats.formattedTotalDuration,
                  textTheme: textTheme,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            height: AppSpacing.buttonHeight,
            child: ElevatedButton.icon(
              onPressed: onStartPractice,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.surface,
                foregroundColor: AppColors.primary,
                elevation: 0,
                shape: const RoundedRectangleBorder(
                  borderRadius: AppRadii.controlBorder,
                ),
              ),
              icon: const Icon(Icons.mic_none_rounded, size: 20),
              label: const Text('Start practice'),
            ),
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    required this.textTheme,
  });

  final String label;
  final String value;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: textTheme.headlineMedium?.copyWith(
            color: AppColors.surface,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          label,
          style: textTheme.bodySmall?.copyWith(color: AppColors.accent),
        ),
      ],
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.type,
    required this.icon,
    required this.meta,
    required this.onTap,
  });

  final SpeakingExerciseType type;
  final IconData icon;
  final String meta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return LexivoraCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      semanticLabel: '${type.label}. ${type.description}',
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.primaryTint,
              borderRadius: AppRadii.controlBorder,
            ),
            child: Icon(icon, color: AppColors.primary, size: 22),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(type.label, style: textTheme.titleSmall),
                const SizedBox(height: AppSpacing.xxs),
                Text(type.description, style: textTheme.bodySmall),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  meta,
                  style: textTheme.labelSmall?.copyWith(
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
        ],
      ),
    );
  }
}

class _AiRoleplayCard extends StatelessWidget {
  const _AiRoleplayCard({
    required this.scenario,
    required this.mode,
    required this.isSignedIn,
    required this.icon,
    required this.onTap,
  });

  final AiRoleplayScenario scenario;
  final AiConnectionMode mode;
  final bool isSignedIn;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final subtitle = switch (scenario) {
      AiRoleplayScenario.everyday =>
        'Context-aware everyday conversation with follow-up questions',
      AiRoleplayScenario.interview =>
        'Interactive job interview with realistic follow-ups and tips',
      AiRoleplayScenario.meeting =>
        'Simulated workplace meeting with coaching feedback',
    };
    final isReady =
        mode == AiConnectionMode.byokGroq ||
        (mode == AiConnectionMode.workerBackend && isSignedIn);
    final statusText = switch (mode) {
      AiConnectionMode.workerBackend =>
        isSignedIn
            ? 'AI conversation practice is available · Voice or text'
            : 'Sign in required · No API key needed',
      AiConnectionMode.byokGroq => 'Optional Groq key active · Voice or text',
      AiConnectionMode.disabled =>
        'AI unavailable · Offline scripted fallback ready',
    };

    return LexivoraCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      semanticLabel: 'AI ${scenario.label}. $subtitle $statusText',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: isReady ? AppColors.primaryTint : AppColors.surfaceMuted,
              borderRadius: AppRadii.controlBorder,
            ),
            child: Icon(
              icon,
              color: isReady ? AppColors.primary : AppColors.textMuted,
              size: 22,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('AI · ${scenario.label}', style: textTheme.titleSmall),
                const SizedBox(height: AppSpacing.xxs),
                Text(subtitle, style: textTheme.bodySmall),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  statusText,
                  style: textTheme.labelSmall?.copyWith(
                    color: isReady ? AppColors.primary : AppColors.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
        ],
      ),
    );
  }
}

class _StructuredModeCard extends StatelessWidget {
  const _StructuredModeCard({
    required this.mode,
    required this.exerciseCount,
    required this.icon,
    required this.onTap,
  });

  final StructuredSpeakingMode mode;
  final int exerciseCount;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final countLabel = mode == StructuredSpeakingMode.oneMinuteSpeaking
        ? '$exerciseCount topics'
        : '$exerciseCount exercises';

    return LexivoraCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      semanticLabel:
          '${mode.label}. ${mode.description} $countLabel. ${mode.audience}.',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.primaryTint,
              borderRadius: AppRadii.controlBorder,
            ),
            child: Icon(icon, color: AppColors.primary, size: 22),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(mode.label, style: textTheme.titleSmall),
                const SizedBox(height: AppSpacing.xxs),
                Text(mode.description, style: textTheme.bodySmall),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xxs,
                  children: [
                    Text(
                      countLabel,
                      style: textTheme.labelSmall?.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${mode.audience} · ${mode.estimatedDurationLabel}',
                      style: textTheme.labelSmall,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
        ],
      ),
    );
  }
}

class _RecentAttemptTile extends StatelessWidget {
  const _RecentAttemptTile({required this.attempt, required this.onTap});

  final SpeakingAttempt attempt;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final dateText = DateFormat('d MMM · HH:mm').format(attempt.timestamp);
    final isEmptySpeech = attempt.recognizedText.trim().isEmpty;
    final statusColor = isEmptySpeech
        ? AppColors.error
        : attempt.transcriptionMatched == false
        ? AppColors.textSecondary
        : AppColors.primary;

    return LexivoraCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  attempt.exerciseTitle ?? attempt.expectedText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall,
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  '${attempt.structuredMode?.label ?? attempt.exerciseType.label} · $dateText',
                  style: textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  attempt.statusLabel,
                  style: textTheme.labelSmall?.copyWith(
                    color: statusColor,
                    fontWeight: FontWeight.w600,
                  ),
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
