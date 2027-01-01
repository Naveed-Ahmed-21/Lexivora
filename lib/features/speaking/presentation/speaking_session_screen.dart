import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/services/speech_recognition_service.dart';
import '../../../core/services/tts_service.dart';
import '../../../core/widgets/lexivora_button.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/lexivora_progress_indicator.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/state_views.dart';
import '../../../shared/providers/app_providers.dart';
import '../../practice/application/learning_level_controller.dart';
import '../../vocabulary/application/vocabulary_providers.dart';
import '../../vocabulary/presentation/widgets/pronunciation_display.dart';
import '../application/speaking_providers.dart';
import '../application/speaking_session_controller.dart';
import '../domain/speaking_models.dart';
import '../domain/structured_speaking_mode.dart';
import 'widgets/speaking_completion_view.dart';
import 'widgets/speaking_listening_indicator.dart';
import 'widgets/speaking_result_view.dart';

/// Active speaking session screen covering active prompt, listening/processing,
/// transcription comparison result, permission/unavailability/error states, and
/// session completion.
class SpeakingSessionScreen extends ConsumerStatefulWidget {
  const SpeakingSessionScreen({super.key});

  @override
  ConsumerState<SpeakingSessionScreen> createState() =>
      _SpeakingSessionScreenState();
}

class _SpeakingSessionScreenState extends ConsumerState<SpeakingSessionScreen>
    with WidgetsBindingObserver {
  bool _showSampleResponse = false;
  bool _isRestartingSession = false;
  late final SpeechRecognitionService _speechService;
  late final TtsService _ttsService;
  late final SpeakingSessionController _sessionController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _speechService = ref.read(speechRecognitionServiceProvider);
    _ttsService = ref.read(ttsServiceProvider);
    _sessionController = ref.read(speakingSessionProvider.notifier);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      // Ensure backgrounding or screen lock cleanly releases the microphone
      // and stops active TTS so resuming never hits a wedged recognizer.
      unawaited(
        ref.read(speakingSessionProvider.notifier).cleanupActiveMedia(),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // Best-effort cleanup using cached references so leaving the screen never
    // leaves the microphone or TTS active, clears active playback state on a
    // microtask, and never touches ref after widget unmount.
    unawaited(_speechService.cancelListening());
    _sessionController.handleScreenDisposed(_ttsService);
    super.dispose();
  }

  void _handleBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.speaking);
    }
  }

  Future<void> _practiceAgain() async {
    if (_isRestartingSession) return;
    setState(() => _isRestartingSession = true);

    try {
      final sessionState = ref.read(speakingSessionProvider);
      final level = ref.read(learningLevelProvider).level;
      final structuredMode = sessionState.structuredMode;
      if (structuredMode != null) {
        if (!mounted) return;
        setState(() => _showSampleResponse = false);
        await ref
            .read(speakingSessionProvider.notifier)
            .startStructuredSession(
              mode: structuredMode,
              preferredLevel: level,
              maxCount:
                  structuredMode == StructuredSpeakingMode.oneMinuteSpeaking
                  ? 1
                  : 5,
            );
        return;
      }

      final type = sessionState.exerciseType;
      final words = await ref.read(allPublishedWordsProvider.future);
      if (!mounted) return;

      setState(() => _showSampleResponse = false);
      await ref
          .read(speakingSessionProvider.notifier)
          .startSession(type: type, words: words, preferredLevel: level);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Could not load vocabulary for a new session. Please try again.',
            ),
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _isRestartingSession = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(speakingSessionProvider);
    final controller = ref.read(speakingSessionProvider.notifier);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => _handleBack(context),
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(state.structuredMode?.label ?? state.exerciseType.label),
      ),
      body: ResponsivePage(
        safeTop: false,
        padding: EdgeInsets.zero,
        child: _buildBody(context, state, controller, textTheme),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    SpeakingSessionState state,
    SpeakingSessionController controller,
    TextTheme textTheme,
  ) {
    if (state.phase == SpeakingSessionPhase.initial) {
      return AppEmptyView(
        title: 'No active session',
        message: 'Choose a speaking category to start practicing aloud.',
        actionLabel: 'Go to Speaking Practice',
        onAction: () => context.go(AppRoutes.speaking),
      );
    }

    if (state.phase == SpeakingSessionPhase.completed) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageHorizontal,
          AppSpacing.sm,
          AppSpacing.pageHorizontal,
          AppSpacing.xl,
        ),
        child: SpeakingCompletionView(
          state: state,
          isRestarting: _isRestartingSession,
          onPracticeAgain: _practiceAgain,
          onViewHistory: () =>
              context.pushReplacement(AppRoutes.speakingHistory),
          onBackHome: () => context.go(AppRoutes.speaking),
        ),
      );
    }

    final exercise = state.currentExercise;
    if (exercise == null) {
      return AppErrorView(
        message:
            state.errorMessage ??
            'No speaking exercises are available right now.',
        retryLabel: 'Back to Speaking',
        onRetry: () => context.go(AppRoutes.speaking),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageHorizontal,
        AppSpacing.sm,
        AppSpacing.pageHorizontal,
        AppSpacing.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xxs,
            children: [
              Text(
                'Exercise ${state.currentIndex + 1} of ${state.totalExercises}',
                style: textTheme.labelMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              Text(
                exercise.difficulty.label,
                style: textTheme.labelSmall?.copyWith(color: AppColors.primary),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          LexivoraProgressBar(
            value: state.progress,
            height: 6,
            semanticLabel:
                'Speaking progress: ${state.currentIndex + 1} of ${state.totalExercises}',
          ),
          const SizedBox(height: AppSpacing.lg),
          if (state.phase == SpeakingSessionPhase.resultAvailable &&
              state.comparison != null)
            SpeakingResultView(
              state: state,
              exercise: exercise,
              comparison: state.comparison!,
              onRetry: () {
                setState(() => _showSampleResponse = false);
                controller.retryCurrent();
              },
              onContinue: () async {
                final moved = await controller.saveAndContinue();
                if (moved && mounted) {
                  setState(() => _showSampleResponse = false);
                }
              },
            )
          else if (state.phase == SpeakingSessionPhase.permissionDenied)
            _StatusRecoveryCard(
              icon: Icons.mic_off_outlined,
              title: 'Microphone permission required',
              message:
                  state.errorMessage ??
                  'Allow microphone and speech recognition access in your device '
                      'settings to transcribe your spoken practice.',
              primaryLabel: 'Try again',
              onPrimary: controller.retryCurrent,
              onSecondary: () => _handleBack(context),
            )
          else if (state.phase == SpeakingSessionPhase.recognitionUnavailable)
            _StatusRecoveryCard(
              icon: Icons.voice_over_off_outlined,
              title: 'Speech recognition unavailable',
              message:
                  state.errorMessage ??
                  'Speech recognition is not supported or currently unavailable '
                      'on this device. You can still listen to reference pronunciation '
                      'with device TTS.',
              primaryLabel: 'Listen with TTS',
              onPrimary: controller.toggleReferenceTts,
              onSecondary: () => _handleBack(context),
            )
          else if (state.phase == SpeakingSessionPhase.error)
            _StatusRecoveryCard(
              icon: Icons.error_outline_rounded,
              title: 'Could not complete recognition',
              message:
                  state.errorMessage ??
                  'Something interrupted speech recognition. Please try again.',
              primaryLabel: 'Retry speaking',
              onPrimary: controller.retryCurrent,
              onSecondary: () => _handleBack(context),
            )
          else
            _buildActiveExercise(context, state, exercise, controller),
        ],
      ),
    );
  }

  Widget _buildActiveExercise(
    BuildContext context,
    SpeakingSessionState state,
    SpeakingExercise exercise,
    SpeakingSessionController controller,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final isWord = exercise.type == SpeakingExerciseType.wordPronunciation;
    final isConversation = exercise.type == SpeakingExerciseType.conversation;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LexivoraCard(
          backgroundColor: AppColors.surface,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isWord) ...[
                Text(exercise.targetText, style: textTheme.displaySmall),
                const SizedBox(height: AppSpacing.xs),
                PronunciationDisplay(
                  learnerFriendly: exercise.phonetic,
                  showMissingFallback: true,
                ),
                if (exercise.partOfSpeech != null &&
                    exercise.partOfSpeech!.trim().isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    exercise.partOfSpeech!,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
                if (exercise.meaning != null &&
                    exercise.meaning!.trim().isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  Text(exercise.meaning!, style: textTheme.bodyLarge),
                ],
                const SizedBox(height: AppSpacing.sm),
                Text(
                  exercise.instruction,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                if (exercise.exampleSentence != null &&
                    exercise.exampleSentence!.trim().isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  const Divider(),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Example',
                    style: textTheme.labelSmall?.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(exercise.exampleSentence!, style: textTheme.bodyMedium),
                ],
              ] else if (isConversation) ...[
                Text(exercise.title, style: textTheme.labelMedium),
                if (exercise.scenario != null &&
                    exercise.scenario!.trim().isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    exercise.scenario!,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.primary,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.xs),
                Text(exercise.targetText, style: textTheme.titleLarge),
                const SizedBox(height: AppSpacing.sm),
                Text(exercise.instruction, style: textTheme.bodyMedium),
                if (exercise.talkingPoints.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    exercise.structuredMode ==
                            StructuredSpeakingMode.interviewPractice
                        ? 'Suggested talking points'
                        : exercise.structuredMode ==
                              StructuredSpeakingMode.oneMinuteSpeaking
                        ? 'Topic guide'
                        : 'Helpful phrases',
                    style: textTheme.labelSmall?.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  for (final point in exercise.talkingPoints)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 3),
                            child: Icon(
                              Icons.circle,
                              size: 5,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Expanded(
                            child: Text(point, style: textTheme.bodySmall),
                          ),
                        ],
                      ),
                    ),
                ],
                if (exercise.sampleResponse != null &&
                    exercise.sampleResponse!.trim().isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  TextButton.icon(
                    onPressed: () => setState(
                      () => _showSampleResponse = !_showSampleResponse,
                    ),
                    icon: Icon(
                      _showSampleResponse
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 18,
                    ),
                    label: Text(
                      _showSampleResponse
                          ? 'Hide sample response'
                          : 'Show sample response',
                    ),
                  ),
                  if (_showSampleResponse) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSpacing.sm + 4),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceMuted,
                        borderRadius: AppRadii.controlBorder,
                      ),
                      child: Text(
                        exercise.sampleResponse!,
                        style: textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ],
              ] else ...[
                Text('Target sentence', style: textTheme.labelSmall),
                const SizedBox(height: AppSpacing.xs),
                Text(exercise.targetText, style: textTheme.titleLarge),
                const SizedBox(height: AppSpacing.sm),
                if (exercise.title.trim().isNotEmpty) ...[
                  Text(
                    'Target word: ${exercise.title}',
                    style: textTheme.labelMedium?.copyWith(
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  PronunciationDisplay(
                    learnerFriendly: exercise.phonetic,
                    compact: true,
                    showMissingFallback: true,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                Text(exercise.instruction, style: textTheme.bodyMedium),
              ],
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  _SpeakingAudioButton(
                    isPlaying: isWord
                        ? state.isTargetWordTtsPlaying
                        : state.isSentenceTtsPlaying,
                    idleLabel: isConversation
                        ? 'Listen to sample'
                        : 'Listen (device TTS)',
                    stopLabel: 'Stop speech',
                    idleSemanticLabel: isConversation
                        ? 'Listen to sample response'
                        : isWord
                        ? 'Listen to ${exercise.targetText}'
                        : 'Listen to sentence',
                    stopSemanticLabel: isConversation
                        ? 'Stop sample audio'
                        : isWord
                        ? 'Stop pronunciation for ${exercise.targetText}'
                        : 'Stop sentence audio',
                    onPressed: state.isBusyListening
                        ? null
                        : () => controller.toggleReferenceTts(
                            source: isWord
                                ? SpeakingPlaybackSource.targetWord
                                : SpeakingPlaybackSource.sentence,
                          ),
                  ),
                  if (!isWord &&
                      !isConversation &&
                      exercise.title.trim().isNotEmpty)
                    _SpeakingAudioButton(
                      isPlaying: state.isTargetWordTtsPlaying,
                      idleLabel: 'Listen to “${exercise.title}”',
                      stopLabel: 'Stop “${exercise.title}”',
                      idleSemanticLabel:
                          'Listen to target word ${exercise.title}',
                      stopSemanticLabel:
                          'Stop pronunciation for ${exercise.title}',
                      onPressed: state.isBusyListening
                          ? null
                          : () => controller.toggleReferenceTts(
                              source: SpeakingPlaybackSource.targetWord,
                              overrideText: exercise.title,
                            ),
                    ),
                ],
              ),
              if (state.ttsErrorMessage != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  state.ttsErrorMessage!,
                  style: textTheme.bodySmall?.copyWith(color: AppColors.error),
                ),
              ],
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Synthesized by device text-to-speech, not human-recorded audio.',
                style: textTheme.bodySmall,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (state.isTimedOneMinuteExercise && state.isBusyListening) ...[
          _OneMinuteTargetTimerCard(state: state),
          const SizedBox(height: AppSpacing.md),
        ],
        if (state.isBusyListening) ...[
          Center(
            child: SpeakingListeningIndicator(
              isListening: state.phase == SpeakingSessionPhase.listening,
              isProcessing: state.phase == SpeakingSessionPhase.processing,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          LexivoraCard(
            backgroundColor: AppColors.surfaceMuted,
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Live transcript',
                  style: textTheme.labelSmall?.copyWith(
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  state.partialTranscription.trim().isEmpty
                      ? 'Waiting for speech…'
                      : state.partialTranscription,
                  style: textTheme.bodyLarge?.copyWith(
                    color: state.partialTranscription.trim().isEmpty
                        ? AppColors.textMuted
                        : AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          LexivoraPrimaryButton(
            label: state.phase == SpeakingSessionPhase.processing
                ? 'Processing…'
                : 'Stop listening',
            icon: Icons.stop_rounded,
            isLoading: state.phase == SpeakingSessionPhase.processing,
            onPressed: state.phase == SpeakingSessionPhase.processing
                ? null
                : controller.stopListening,
          ),
          const SizedBox(height: AppSpacing.sm),
          LexivoraSecondaryButton(
            label: 'Cancel',
            icon: Icons.close_rounded,
            onPressed: controller.cancelListening,
          ),
        ] else ...[
          LexivoraPrimaryButton(
            label: 'Speak',
            icon: Icons.mic_none_rounded,
            onPressed: controller.startListening,
          ),
          if (isConversation) ...[
            const SizedBox(height: AppSpacing.sm),
            _TypedResponsePanel(
              key: ValueKey('typed_${exercise.id}'),
              onSubmit: controller.submitTypedResponse,
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Speech-to-text compares your recognized words against the prompt. '
            'It does not evaluate pronunciation quality.',
            style: textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }
}

class _TypedResponsePanel extends StatefulWidget {
  const _TypedResponsePanel({super.key, required this.onSubmit});

  final ValueChanged<String> onSubmit;

  @override
  State<_TypedResponsePanel> createState() => _TypedResponsePanelState();
}

class _TypedResponsePanelState extends State<_TypedResponsePanel> {
  final _controller = TextEditingController();
  bool _expanded = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    FocusScope.of(context).unfocus();
    widget.onSubmit(text);
    _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    if (!_expanded) {
      return LexivoraSecondaryButton(
        label: 'Type response instead',
        icon: Icons.keyboard_outlined,
        onPressed: () => setState(() => _expanded = true),
      );
    }

    return LexivoraCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Type your response', style: textTheme.titleSmall),
              ),
              IconButton(
                tooltip: 'Close typed response',
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () => setState(() => _expanded = false),
              ),
            ],
          ),
          TextField(
            controller: _controller,
            minLines: 2,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Write your reply in your own words…',
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          LexivoraSecondaryButton(
            label: 'Submit response',
            icon: Icons.check_rounded,
            onPressed: _controller.text.trim().isEmpty ? null : _submit,
          ),
        ],
      ),
    );
  }
}

class _OneMinuteTargetTimerCard extends StatelessWidget {
  const _OneMinuteTargetTimerCard({required this.state});

  final SpeakingSessionState state;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final target = state.activeTargetDurationSeconds ?? 60;
    final elapsed = state.elapsedListeningSeconds;
    final remaining = state.remainingTargetSeconds ?? target;
    final reached = state.targetReached;
    final ratio = target <= 0 ? 0.0 : (elapsed / target).clamp(0.0, 1.0);

    return LexivoraCard(
      backgroundColor: reached ? AppColors.primaryTint : AppColors.surface,
      borderColor: reached ? AppColors.primary : AppColors.border,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xxs,
            children: [
              Text(
                reached ? 'Target reached' : '60-second target',
                style: textTheme.titleSmall?.copyWith(
                  color: reached ? AppColors.primary : AppColors.textPrimary,
                ),
              ),
              Text(
                reached ? '${elapsed}s elapsed' : '${remaining}s left',
                style: textTheme.titleSmall?.copyWith(
                  color: AppColors.primary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          LexivoraProgressBar(
            value: ratio,
            height: 6,
            fillColor: AppColors.primary,
            semanticLabel: reached
                ? '60-second listening target reached'
                : '$remaining seconds remaining of $target-second target',
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            reached
                ? 'Target active listening time reached. Tap Stop listening when you finish speaking.'
                : 'Tracks active listening time (not continuous speech detection). You can stop early anytime.',
            style: textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _StatusRecoveryCard extends StatelessWidget {
  const _StatusRecoveryCard({
    required this.icon,
    required this.title,
    required this.message,
    required this.primaryLabel,
    required this.onPrimary,
    required this.onSecondary,
  });

  final IconData icon;
  final String title;
  final String message;
  final String primaryLabel;
  final VoidCallback onPrimary;
  final VoidCallback onSecondary;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return LexivoraCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.errorTint,
                borderRadius: AppRadii.pillBorder,
              ),
              child: Icon(icon, size: 26, color: AppColors.error),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            title,
            style: textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            message,
            style: textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.lg),
          LexivoraPrimaryButton(label: primaryLabel, onPressed: onPrimary),
          const SizedBox(height: AppSpacing.sm),
          LexivoraSecondaryButton(label: 'Go back', onPressed: onSecondary),
        ],
      ),
    );
  }
}

class _SpeakingAudioButton extends StatelessWidget {
  const _SpeakingAudioButton({
    required this.isPlaying,
    required this.idleLabel,
    required this.stopLabel,
    required this.idleSemanticLabel,
    required this.stopSemanticLabel,
    required this.onPressed,
  });

  final bool isPlaying;
  final String idleLabel;
  final String stopLabel;
  final String idleSemanticLabel;
  final String stopSemanticLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: isPlaying ? stopSemanticLabel : idleSemanticLabel,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        style: isPlaying
            ? OutlinedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.surface,
                side: const BorderSide(color: AppColors.primary),
              )
            : null,
        icon: Icon(
          isPlaying ? Icons.stop_rounded : Icons.volume_up_outlined,
          size: 20,
        ),
        label: Text(
          isPlaying ? stopLabel : idleLabel,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
