import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/widgets/lexivora_button.dart';
import '../../../../core/widgets/lexivora_card.dart';
import '../../../auth/application/auth_providers.dart';
import '../../../practice/application/learning_level_controller.dart';
import '../../../vocabulary/application/meaning_language_controller.dart';
import '../../application/ai_backend_providers.dart';
import '../../application/ai_feedback_controller.dart';
import '../../domain/ai_models.dart';

/// Optional, clearly labeled AI language feedback panel embedded below the
/// offline speech-to-text comparison result.
///
/// Strictly separates:
/// 1. Speech recognition output (transcript)
/// 2. Heuristic pace feedback
/// 3. AI-generated text language feedback (grammar, structure, vocabulary,
///    clarity, improved answer)
/// 4. Unavailable phoneme-level pronunciation assessment
class AiFeedbackSection extends ConsumerWidget {
  const AiFeedbackSection({
    super.key,
    required this.attemptId,
    required this.mode,
    required this.promptText,
    required this.transcript,
  });

  final String attemptId;
  final String mode;
  final String promptText;
  final String transcript;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trimmedTranscript = transcript.trim();
    if (trimmedTranscript.isEmpty) {
      return const SizedBox.shrink();
    }

    final aiSettings = ref.watch(aiSettingsProvider);
    final isSignedIn = ref.watch(
      authControllerProvider.select((s) => s.isSignedIn),
    );
    final feedbackState = ref.watch(aiFeedbackControllerProvider);
    final needsWorkerSignIn =
        aiSettings.mode == AiConnectionMode.workerBackend && !isSignedIn;
    final matchesAttempt = feedbackState.attemptId == attemptId;
    final textTheme = Theme.of(context).textTheme;

    void request() {
      final level = ref.read(learningLevelProvider).level;
      final language = ref.read(meaningLanguageProvider).code;
      ref
          .read(aiFeedbackControllerProvider.notifier)
          .requestFeedback(
            EvaluateSpeakingRequest(
              attemptId: attemptId,
              mode: mode,
              promptText: promptText,
              transcript: trimmedTranscript,
              level: level,
              meaningLanguage: language,
            ),
          );
    }

    return LexivoraCard(
      backgroundColor: AppColors.surface,
      borderColor:
          matchesAttempt && feedbackState.status == AiFeedbackStatus.ready
          ? AppColors.primary
          : AppColors.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: aiSettings.isAvailable
                    ? AppColors.primaryTint
                    : AppColors.surfaceMuted,
                borderRadius: AppRadii.pillBorder,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    aiSettings.isAvailable
                        ? Icons.auto_awesome_rounded
                        : Icons.tune_rounded,
                    size: 14,
                    color: aiSettings.isAvailable
                        ? AppColors.primary
                        : AppColors.textMuted,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      aiSettings.isAvailable
                          ? 'AI language feedback'
                          : 'Optional AI feedback',
                      style: textTheme.labelSmall?.copyWith(
                        color: aiSettings.isAvailable
                            ? AppColors.primary
                            : AppColors.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (needsWorkerSignIn) ...[
            Text(
              'Sign in to get AI feedback powered by Articulation AI — no API '
              'key needed. Offline transcript comparison and pace feedback '
              'remain available.',
              style: textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.sm),
            LexivoraPrimaryButton(
              label: 'Sign in for AI feedback',
              icon: Icons.login_rounded,
              onPressed: () {
                if (GoRouter.maybeOf(context) != null) {
                  context.push(AppRoutes.account);
                }
              },
            ),
          ] else if (!aiSettings.isAvailable) ...[
            Text(
              'AI language feedback is not configured in this build yet. '
              'Offline transcript comparison and pace feedback remain '
              'available.',
              style: textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.sm),
            LexivoraSecondaryButton(
              label: 'Set up free AI feedback',
              icon: Icons.settings_outlined,
              onPressed: () {
                if (GoRouter.maybeOf(context) != null) {
                  context.push(AppRoutes.aiSettings);
                }
              },
            ),
          ] else if (matchesAttempt &&
              feedbackState.status == AiFeedbackStatus.loading) ...[
            Row(
              children: [
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Analyzing your transcript for grammar, vocabulary, and '
                    'clarity…',
                    style: textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ] else if (matchesAttempt &&
              feedbackState.status == AiFeedbackStatus.ready &&
              feedbackState.response != null) ...[
            _AiFeedbackBody(response: feedbackState.response!),
            const SizedBox(height: AppSpacing.sm),
            TextButton.icon(
              onPressed: request,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Regenerate AI feedback'),
            ),
          ] else ...[
            if (matchesAttempt &&
                feedbackState.status == AiFeedbackStatus.error &&
                feedbackState.errorMessage != null) ...[
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: AppColors.errorTint,
                  borderRadius: AppRadii.controlBorder,
                ),
                child: Text(
                  feedbackState.errorMessage!,
                  style: textTheme.bodySmall?.copyWith(color: AppColors.error),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
            ] else ...[
              Text(
                'Analyze your recognized transcript for grammar, sentence '
                'construction, vocabulary usage, clarity, and a stronger '
                'alternative sentence.',
                style: textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            if (matchesAttempt &&
                feedbackState.status == AiFeedbackStatus.error &&
                feedbackState.isAuthRequired)
              LexivoraPrimaryButton(
                label: 'Sign in for AI feedback',
                icon: Icons.login_rounded,
                onPressed: () {
                  if (GoRouter.maybeOf(context) != null) {
                    context.push(AppRoutes.account);
                  }
                },
              )
            else
              LexivoraSecondaryButton(
                label:
                    matchesAttempt &&
                        feedbackState.status == AiFeedbackStatus.error
                    ? 'Retry AI feedback'
                    : 'Get AI language feedback',
                icon: Icons.auto_awesome_rounded,
                onPressed: request,
              ),
          ],
        ],
      ),
    );
  }
}

class _AiFeedbackBody extends StatelessWidget {
  const _AiFeedbackBody({required this.response});

  final EvaluateSpeakingResponse response;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'AI-generated coaching (text transcript only)',
          style: textTheme.labelSmall?.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (response.grammarNotes.isNotEmpty) ...[
          _ListSection(
            title: 'Grammar',
            items: response.grammarNotes,
            textTheme: textTheme,
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        _TextSection(
          title: 'Sentence construction',
          body: response.sentenceStructure,
          textTheme: textTheme,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (response.vocabularyNotes.isNotEmpty) ...[
          _ListSection(
            title: 'Vocabulary usage',
            items: response.vocabularyNotes,
            textTheme: textTheme,
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        _TextSection(
          title: 'Clarity of expression',
          body: response.clarity,
          textTheme: textTheme,
        ),
        const SizedBox(height: AppSpacing.sm),
        _TextSection(
          title: 'Relevance',
          body: response.relevance,
          textTheme: textTheme,
        ),
        const SizedBox(height: AppSpacing.sm),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.sm + 2),
          decoration: BoxDecoration(
            color: AppColors.primaryTint,
            borderRadius: AppRadii.controlBorder,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Suggested alternative',
                style: textTheme.labelSmall?.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(response.improvedAnswer, style: textTheme.bodyMedium),
            ],
          ),
        ),
        if (response.learningSuggestions.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          _ListSection(
            title: 'Suggestions to improve',
            items: response.learningSuggestions,
            textTheme: textTheme,
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        const Divider(),
        const SizedBox(height: AppSpacing.xs),
        Text(
          '${response.limitationsNotice} Phoneme-level pronunciation scoring '
          'is not available.',
          style: textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
        ),
      ],
    );
  }
}

class _TextSection extends StatelessWidget {
  const _TextSection({
    required this.title,
    required this.body,
    required this.textTheme,
  });

  final String title;
  final String body;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: textTheme.labelMedium?.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(body, style: textTheme.bodySmall),
      ],
    );
  }
}

class _ListSection extends StatelessWidget {
  const _ListSection({
    required this.title,
    required this.items,
    required this.textTheme,
  });

  final String title;
  final List<String> items;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: textTheme.labelMedium?.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.arrow_right_rounded,
                    size: 16,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 2),
                Expanded(child: Text(item, style: textTheme.bodySmall)),
              ],
            ),
          ),
      ],
    );
  }
}
