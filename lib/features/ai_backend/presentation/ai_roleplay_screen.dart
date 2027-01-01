import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/lexivora_button.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/lexivora_text_field.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/application/auth_providers.dart';
import '../../practice/application/learning_level_controller.dart';
import '../../speaking/domain/structured_speaking_mode.dart';
import '../application/ai_backend_providers.dart';
import '../application/ai_roleplay_controller.dart';
import '../domain/ai_models.dart';

/// Genuine multi-turn AI conversation partner screen for Daily Conversation,
/// Interview Practice, and Meeting Practice.
///
/// Supports speech-to-text input, typed-response fallback, optional TTS
/// playback, coaching tips, retry on network/rate-limit errors, clear offline
/// fallback to curated scripted roleplays, and an AI completion summary.
class AiRoleplayScreen extends ConsumerStatefulWidget {
  const AiRoleplayScreen({super.key, required this.scenarioKey});

  final String scenarioKey;

  @override
  ConsumerState<AiRoleplayScreen> createState() => _AiRoleplayScreenState();
}

class _AiRoleplayScreenState extends ConsumerState<AiRoleplayScreen> {
  final _textController = TextEditingController();
  final _scrollController = ScrollController();
  bool _showTypedInput = false;
  bool _started = false;

  AiRoleplayScenario get _scenario =>
      AiRoleplayScenario.values
          .where((s) => s.key == widget.scenarioKey)
          .firstOrNull ??
      AiRoleplayScenario.everyday;

  String get _offlineExercisesRoute => switch (_scenario) {
    AiRoleplayScenario.everyday => AppRoutes.speakingExercisesPath(
      StructuredSpeakingMode.dailyConversation.key,
    ),
    AiRoleplayScenario.interview => AppRoutes.speakingExercisesPath(
      StructuredSpeakingMode.interviewPractice.key,
    ),
    AiRoleplayScenario.meeting => AppRoutes.speakingExercisesPath(
      StructuredSpeakingMode.meetingPractice.key,
    ),
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _maybeAutoStart(ref.read(aiSettingsProvider));
    });
  }

  void _maybeAutoStart(AiSettingsState aiSettings) {
    if (_started || !aiSettings.isLoaded) return;
    if (aiSettings.mode == AiConnectionMode.workerBackend &&
        !ref.read(authControllerProvider).isSignedIn) {
      return;
    }
    _started = true;
    if (aiSettings.isAvailable) {
      _startConversation();
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _startConversation() {
    final level = ref.read(learningLevelProvider).level;
    ref
        .read(aiRoleplayControllerProvider.notifier)
        .startSession(scenario: _scenario, level: level);
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _sendTyped() async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;
    _textController.clear();
    FocusScope.of(context).unfocus();
    await ref
        .read(aiRoleplayControllerProvider.notifier)
        .sendUserResponse(text);
  }

  @override
  Widget build(BuildContext context) {
    final aiSettings = ref.watch(aiSettingsProvider);
    final authState = ref.watch(authControllerProvider);
    final state = ref.watch(aiRoleplayControllerProvider);
    final controller = ref.read(aiRoleplayControllerProvider.notifier);
    final textTheme = Theme.of(context).textTheme;

    ref.listen<AiSettingsState>(aiSettingsProvider, (prev, next) {
      if (next.isLoaded) {
        _maybeAutoStart(next);
      }
    });
    ref.listen<bool>(authControllerProvider.select((s) => s.isSignedIn), (
      prev,
      next,
    ) {
      if (next && !(prev ?? false)) {
        _maybeAutoStart(ref.read(aiSettingsProvider));
      }
    });
    ref.listen<AiRoleplayState>(aiRoleplayControllerProvider, (prev, next) {
      if (prev?.messages.length != next.messages.length) {
        _scrollToBottom();
      }
    });

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text('AI · ${_scenario.label}'),
        actions: [
          if (state.hasUserTurn &&
              state.status != AiRoleplayStatus.completed &&
              !state.isBusy)
            TextButton(
              onPressed: controller.finishSession,
              child: const Text('Finish'),
            ),
        ],
      ),
      body: ResponsivePage(
        safeTop: false,
        padding: EdgeInsets.zero,
        child: !aiSettings.isLoaded
            ? const AppLoadingView(message: 'Checking AI availability')
            : aiSettings.mode == AiConnectionMode.workerBackend &&
                  !authState.isSignedIn
            ? _StartErrorView(
                message:
                    'Sign in to start live AI conversation practice powered '
                    'by Articulation AI — no API key needed. You can also '
                    'continue with offline scripted practice.',
                isUnavailable: false,
                isAuthRequired: true,
                onRetry: _startConversation,
                onSignIn: () {
                  if (GoRouter.maybeOf(context) != null) {
                    context.push(AppRoutes.account);
                  }
                },
                onSetupAi: () {
                  if (GoRouter.maybeOf(context) != null) {
                    context.push(AppRoutes.aiSettings);
                  }
                },
                onUseOffline: () {
                  if (GoRouter.maybeOf(context) != null) {
                    context.push(_offlineExercisesRoute);
                  }
                },
              )
            : !aiSettings.isAvailable && state.status != AiRoleplayStatus.active
            ? _UnconfiguredView(
                scenario: _scenario,
                onSetupAi: () {
                  if (GoRouter.maybeOf(context) != null) {
                    context.push(AppRoutes.aiSettings);
                  }
                },
                onUseOffline: () {
                  if (GoRouter.maybeOf(context) != null) {
                    context.push(_offlineExercisesRoute);
                  }
                },
              )
            : switch (state.status) {
                AiRoleplayStatus.idle ||
                AiRoleplayStatus.starting => const AppLoadingView(
                  message: 'Starting AI conversation partner',
                ),
                AiRoleplayStatus.completing => const AppLoadingView(
                  message: 'Summarizing your session feedback',
                ),
                AiRoleplayStatus.completed when state.summary != null =>
                  _RoleplaySummaryView(
                    summary: state.summary!,
                    scenario: _scenario,
                    onPracticeAgain: _startConversation,
                    onDone: () {
                      if (context.canPop()) {
                        context.pop();
                      } else if (GoRouter.maybeOf(context) != null) {
                        context.go(AppRoutes.speaking);
                      }
                    },
                  ),
                AiRoleplayStatus.error when state.sessionId == null =>
                  _StartErrorView(
                    message:
                        state.errorMessage ??
                        'Could not start the AI conversation right now.',
                    isUnavailable: state.isUnavailable,
                    isAuthRequired: state.isAuthRequired,
                    onRetry: _startConversation,
                    onSignIn: () {
                      if (GoRouter.maybeOf(context) != null) {
                        context.push(AppRoutes.account);
                      }
                    },
                    onSetupAi: () {
                      if (GoRouter.maybeOf(context) != null) {
                        context.push(AppRoutes.aiSettings);
                      }
                    },
                    onUseOffline: () {
                      if (GoRouter.maybeOf(context) != null) {
                        context.push(_offlineExercisesRoute);
                      }
                    },
                  ),
                _ => Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.pageHorizontal,
                        AppSpacing.xs,
                        AppSpacing.pageHorizontal,
                        AppSpacing.xs,
                      ),
                      child: LexivoraCard(
                        backgroundColor: AppColors.primaryTint,
                        borderColor: AppColors.primary,
                        padding: const EdgeInsets.all(AppSpacing.sm + 2),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.auto_awesome_rounded,
                              size: 16,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Expanded(
                              child: Text(
                                state.objective ?? 'AI conversation partner · Reply with voice or text.',
                                style: textTheme.bodySmall?.copyWith(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Text(
                              '${state.completedUserTurns}/${state.maxTurns}',
                              style: textTheme.labelSmall?.copyWith(
                                color: AppColors.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.pageHorizontal,
                          AppSpacing.sm,
                          AppSpacing.pageHorizontal,
                          AppSpacing.md,
                        ),
                        itemCount: state.messages.length,
                        itemBuilder: (context, index) {
                          final msg = state.messages[index];
                          return _MessageBubble(
                            message: msg,
                            onListen: msg.isUser
                                ? null
                                : () => controller.speakMessage(msg.text),
                          );
                        },
                      ),
                    ),
                    if (state.liveTranscript.trim().isNotEmpty &&
                        state.status == AiRoleplayStatus.listening)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.pageHorizontal,
                        ),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(AppSpacing.sm),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceMuted,
                            borderRadius: AppRadii.controlBorder,
                            border: Border.all(color: AppColors.primary),
                          ),
                          child: Text(
                            state.liveTranscript,
                            style: textTheme.bodySmall,
                          ),
                        ),
                      ),
                    if (state.errorMessage != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.pageHorizontal,
                          AppSpacing.xs,
                          AppSpacing.pageHorizontal,
                          0,
                        ),
                        child: LexivoraCard(
                          backgroundColor: AppColors.errorTint,
                          borderColor: AppColors.error,
                          padding: const EdgeInsets.all(AppSpacing.sm),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                state.errorMessage!,
                                style: textTheme.bodySmall?.copyWith(
                                  color: AppColors.error,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Wrap(
                                spacing: AppSpacing.sm,
                                children: [
                                  if (state.pendingRetryText != null)
                                    TextButton(
                                      onPressed: state.isBusy
                                          ? null
                                          : controller.retryLastResponse,
                                      child: const Text('Retry send'),
                                    ),
                                  TextButton(
                                    onPressed: () {
                                      if (GoRouter.maybeOf(context) != null) {
                                        context.push(_offlineExercisesRoute);
                                      }
                                    },
                                    child: const Text('Use offline practice'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    _InputDock(
                      state: state,
                      showTypedInput: _showTypedInput,
                      textController: _textController,
                      onToggleTyped: () =>
                          setState(() => _showTypedInput = !_showTypedInput),
                      onStartListening: controller.startListening,
                      onStopListening: controller.stopListening,
                      onSendTyped: _sendTyped,
                    ),
                  ],
                ),
              },
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, this.onListen});

  final AiRoleplayMessage message;
  final VoidCallback? onListen;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final align = message.isUser
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm + 2),
      child: Column(
        crossAxisAlignment: align,
        children: [
          Container(
            constraints: const BoxConstraints(maxWidth: 340),
            padding: const EdgeInsets.all(AppSpacing.md - 2),
            decoration: BoxDecoration(
              color: message.isUser ? AppColors.primary : AppColors.surface,
              borderRadius: AppRadii.cardBorder,
              border: message.isUser
                  ? null
                  : Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message.isUser ? 'You' : 'AI partner',
                  style: textTheme.labelSmall?.copyWith(
                    color: message.isUser
                        ? AppColors.accent
                        : AppColors.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  message.text,
                  style: textTheme.bodyMedium?.copyWith(
                    color: message.isUser
                        ? AppColors.surface
                        : AppColors.textPrimary,
                  ),
                ),
                if (onListen != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  InkWell(
                    onTap: onListen,
                    borderRadius: AppRadii.controlBorder,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.volume_up_outlined,
                            size: 16,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Listen',
                            style: textTheme.labelSmall?.copyWith(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (!message.isUser &&
              message.quickTip != null &&
              message.quickTip!.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Container(
              constraints: const BoxConstraints(maxWidth: 340),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm + 2,
                vertical: AppSpacing.xs + 2,
              ),
              decoration: BoxDecoration(
                color: AppColors.surfaceMuted,
                borderRadius: AppRadii.controlBorder,
              ),
              child: Text(
                'AI tip: ${message.quickTip!}',
                style: textTheme.labelSmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _InputDock extends StatelessWidget {
  const _InputDock({
    required this.state,
    required this.showTypedInput,
    required this.textController,
    required this.onToggleTyped,
    required this.onStartListening,
    required this.onStopListening,
    required this.onSendTyped,
  });

  final AiRoleplayState state;
  final bool showTypedInput;
  final TextEditingController textController;
  final VoidCallback onToggleTyped;
  final VoidCallback onStartListening;
  final VoidCallback onStopListening;
  final VoidCallback onSendTyped;

  @override
  Widget build(BuildContext context) {
    final isListening = state.status == AiRoleplayStatus.listening;
    final isSending = state.status == AiRoleplayStatus.sending;

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageHorizontal,
          AppSpacing.sm,
          AppSpacing.pageHorizontal,
          AppSpacing.md,
        ),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showTypedInput) ...[
              Row(
                children: [
                  Expanded(
                    child: LexivoraTextField(
                      controller: textController,
                      label: 'Type your reply',
                      hintText: 'Write a natural response…',
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => onSendTyped(),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  IconButton.filled(
                    tooltip: 'Send reply',
                    onPressed: isSending ? null : onSendTyped,
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: AppColors.surface,
                    ),
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
            Row(
              children: [
                Expanded(
                  child: LexivoraPrimaryButton(
                    label: isSending
                        ? 'AI is replying…'
                        : isListening
                        ? 'Stop & send'
                        : 'Speak reply',
                    icon: isListening ? Icons.stop_rounded : Icons.mic_rounded,
                    isLoading: isSending,
                    onPressed: isSending
                        ? null
                        : isListening
                        ? onStopListening
                        : onStartListening,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                IconButton.outlined(
                  tooltip: showTypedInput ? 'Hide keyboard' : 'Type reply',
                  onPressed: isListening || isSending ? null : onToggleTyped,
                  icon: Icon(
                    showTypedInput
                        ? Icons.keyboard_hide_outlined
                        : Icons.keyboard_outlined,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _UnconfiguredView extends StatelessWidget {
  const _UnconfiguredView({
    required this.scenario,
    required this.onSetupAi,
    required this.onUseOffline,
  });

  final AiRoleplayScenario scenario;
  final VoidCallback onSetupAi;
  final VoidCallback onUseOffline;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.pageHorizontal),
      child: Center(
        child: LexivoraCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(
                Icons.auto_awesome_outlined,
                color: AppColors.primary,
                size: 36,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Connect free AI for ${scenario.label}',
                style: textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Add your own free Groq API key (encrypted on this device, no '
                'credit card required) to practice live multi-turn AI '
                'conversations, or use the offline curated roleplays right now.',
                style: textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.md),
              LexivoraPrimaryButton(
                label: 'Set up AI practice',
                icon: Icons.settings_outlined,
                onPressed: onSetupAi,
              ),
              const SizedBox(height: AppSpacing.sm),
              LexivoraSecondaryButton(
                label: 'Use offline practice',
                icon: Icons.forum_outlined,
                onPressed: onUseOffline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StartErrorView extends StatelessWidget {
  const _StartErrorView({
    required this.message,
    required this.isUnavailable,
    required this.isAuthRequired,
    required this.onRetry,
    required this.onSignIn,
    required this.onSetupAi,
    required this.onUseOffline,
  });

  final String message;
  final bool isUnavailable;
  final bool isAuthRequired;
  final VoidCallback onRetry;
  final VoidCallback onSignIn;
  final VoidCallback onSetupAi;
  final VoidCallback onUseOffline;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.pageHorizontal),
      child: Center(
        child: LexivoraCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                color: AppColors.error,
                size: 36,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                isAuthRequired
                    ? 'Sign in to use AI practice'
                    : 'Could not start AI conversation',
                style: textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                message,
                style: textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.md),
              if (isAuthRequired)
                LexivoraPrimaryButton(
                  label: 'Sign in',
                  icon: Icons.login_rounded,
                  onPressed: onSignIn,
                )
              else if (isUnavailable)
                LexivoraPrimaryButton(
                  label: 'Open AI settings',
                  icon: Icons.settings_outlined,
                  onPressed: onSetupAi,
                )
              else
                LexivoraPrimaryButton(
                  label: 'Retry',
                  icon: Icons.refresh_rounded,
                  onPressed: onRetry,
                ),
              const SizedBox(height: AppSpacing.sm),
              LexivoraSecondaryButton(
                label: 'Use offline practice',
                icon: Icons.forum_outlined,
                onPressed: onUseOffline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleplaySummaryView extends StatelessWidget {
  const _RoleplaySummaryView({
    required this.summary,
    required this.scenario,
    required this.onPracticeAgain,
    required this.onDone,
  });

  final CompleteRoleplayResponse summary;
  final AiRoleplayScenario scenario;
  final VoidCallback onPracticeAgain;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageHorizontal,
        AppSpacing.md,
        AppSpacing.pageHorizontal,
        AppSpacing.xl,
      ),
      children: [
        LexivoraCard(
          backgroundColor: AppColors.primaryTint,
          borderColor: AppColors.primary,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'AI-generated session summary · ${scenario.label}',
                style: textTheme.labelSmall?.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(summary.summary, style: textTheme.bodyMedium),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (summary.strengths.isNotEmpty)
          _SummaryListCard(title: 'Strengths', items: summary.strengths),
        if (summary.improvements.isNotEmpty)
          _SummaryListCard(
            title: 'Areas to improve',
            items: summary.improvements,
          ),
        if (summary.grammarFocus.isNotEmpty)
          _SummaryListCard(title: 'Grammar focus', items: summary.grammarFocus),
        if (summary.vocabularySuggestions.isNotEmpty)
          _SummaryListCard(
            title: 'Vocabulary suggestions',
            items: summary.vocabularySuggestions,
          ),
        LexivoraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Next practice suggestion', style: textTheme.titleSmall),
              const SizedBox(height: AppSpacing.xs),
              Text(summary.nextPracticeSuggestion, style: textTheme.bodyMedium),
              const SizedBox(height: AppSpacing.sm),
              const Divider(),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '${summary.limitationsNotice} Phoneme-level pronunciation '
                'assessment is not available.',
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        LexivoraPrimaryButton(
          label: 'Start new conversation',
          icon: Icons.refresh_rounded,
          onPressed: onPracticeAgain,
        ),
        const SizedBox(height: AppSpacing.sm),
        LexivoraSecondaryButton(
          label: 'Back to Speaking Practice',
          icon: Icons.arrow_back_rounded,
          onPressed: onDone,
        ),
      ],
    );
  }
}

class _SummaryListCard extends StatelessWidget {
  const _SummaryListCard({required this.title, required this.items});

  final String title;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: LexivoraCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: textTheme.titleSmall),
            const SizedBox(height: AppSpacing.xs),
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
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
                    const SizedBox(width: 4),
                    Expanded(child: Text(item, style: textTheme.bodySmall)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
