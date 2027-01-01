import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/services/speech_recognition_service.dart';
import '../../../shared/providers/app_providers.dart';
import '../../practice/domain/learning_level.dart';
import '../domain/ai_models.dart';
import 'ai_backend_providers.dart';

enum AiRoleplayStatus {
  idle,
  starting,
  active,
  listening,
  sending,
  completing,
  completed,
  error,
}

class AiRoleplayMessage {
  const AiRoleplayMessage({
    required this.role,
    required this.text,
    this.quickTip,
  });

  /// `'assistant'` or `'user'`.
  final String role;
  final String text;
  final String? quickTip;

  bool get isUser => role == 'user';
  AiRoleplayTurn toTurn() => AiRoleplayTurn(role: role, text: text);
}

class AiRoleplayState {
  AiRoleplayState({
    this.status = AiRoleplayStatus.idle,
    this.scenario = AiRoleplayScenario.everyday,
    this.level = LearningLevel.intermediate,
    this.sessionId,
    this.objective,
    List<String> suggestedPrompts = const [],
    List<AiRoleplayMessage> messages = const [],
    this.maxTurns = 6,
    this.completedUserTurns = 0,
    this.liveTranscript = '',
    this.pendingRetryText,
    this.summary,
    this.errorMessage,
    this.isRateLimited = false,
    this.isUnavailable = false,
    this.isAuthRequired = false,
    this.isSpeakingTts = false,
    this.canFinishEarly = false,
  }) : suggestedPrompts = List<String>.unmodifiable(suggestedPrompts),
       messages = List<AiRoleplayMessage>.unmodifiable(messages);

  final AiRoleplayStatus status;
  final AiRoleplayScenario scenario;
  final LearningLevel level;
  final String? sessionId;
  final String? objective;
  final List<String> suggestedPrompts;
  final List<AiRoleplayMessage> messages;
  final int maxTurns;
  final int completedUserTurns;
  final String liveTranscript;
  final String? pendingRetryText;
  final CompleteRoleplayResponse? summary;
  final String? errorMessage;
  final bool isRateLimited;
  final bool isUnavailable;
  final bool isAuthRequired;
  final bool isSpeakingTts;
  final bool canFinishEarly;

  bool get hasUserTurn => messages.any((m) => m.isUser);
  bool get isBusy =>
      status == AiRoleplayStatus.starting ||
      status == AiRoleplayStatus.sending ||
      status == AiRoleplayStatus.completing;

  AiRoleplayState copyWith({
    AiRoleplayStatus? status,
    AiRoleplayScenario? scenario,
    LearningLevel? level,
    String? sessionId,
    String? objective,
    List<String>? suggestedPrompts,
    List<AiRoleplayMessage>? messages,
    int? maxTurns,
    int? completedUserTurns,
    String? liveTranscript,
    String? pendingRetryText,
    bool clearPendingRetry = false,
    CompleteRoleplayResponse? summary,
    bool clearSummary = false,
    String? errorMessage,
    bool clearError = false,
    bool? isRateLimited,
    bool? isUnavailable,
    bool? isAuthRequired,
    bool? isSpeakingTts,
    bool? canFinishEarly,
  }) {
    return AiRoleplayState(
      status: status ?? this.status,
      scenario: scenario ?? this.scenario,
      level: level ?? this.level,
      sessionId: sessionId ?? this.sessionId,
      objective: objective ?? this.objective,
      suggestedPrompts: suggestedPrompts ?? this.suggestedPrompts,
      messages: messages ?? this.messages,
      maxTurns: maxTurns ?? this.maxTurns,
      completedUserTurns: completedUserTurns ?? this.completedUserTurns,
      liveTranscript: liveTranscript ?? this.liveTranscript,
      pendingRetryText: clearPendingRetry
          ? null
          : (pendingRetryText ?? this.pendingRetryText),
      summary: clearSummary ? null : (summary ?? this.summary),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      isRateLimited: isRateLimited ?? this.isRateLimited,
      isUnavailable: isUnavailable ?? this.isUnavailable,
      isAuthRequired: isAuthRequired ?? this.isAuthRequired,
      isSpeakingTts: isSpeakingTts ?? this.isSpeakingTts,
      canFinishEarly: canFinishEarly ?? this.canFinishEarly,
    );
  }
}

/// Manages a live, multi-turn AI conversation session with full context
/// history, speech recognition input, typed fallback, optional TTS playback,
/// retry handling, and AI-generated completion summary.
class AiRoleplayController extends Notifier<AiRoleplayState> {
  int _sessionGen = 0;
  int _listenGen = 0;
  int _turnSeq = 0;

  @override
  AiRoleplayState build() {
    final speechService = ref.read(speechRecognitionServiceProvider);
    final ttsService = ref.read(ttsServiceProvider);
    ref.onDispose(() {
      _sessionGen++;
      _listenGen++;
      unawaited(speechService.cancelListening());
      unawaited(ttsService.stop());
    });
    return AiRoleplayState();
  }

  Future<void> startSession({
    required AiRoleplayScenario scenario,
    required LearningLevel level,
    String? goal,
  }) async {
    final gen = ++_sessionGen;
    _listenGen++;
    unawaited(ref.read(speechRecognitionServiceProvider).cancelListening());
    unawaited(ref.read(ttsServiceProvider).stop());

    state = AiRoleplayState(
      status: AiRoleplayStatus.starting,
      scenario: scenario,
      level: level,
    );

    try {
      final response = await ref
          .read(aiBackendServiceProvider)
          .startRoleplaySession(
            StartRoleplayRequest(scenario: scenario, level: level, goal: goal),
          );
      if (!ref.mounted || gen != _sessionGen) return;
      state = state.copyWith(
        status: AiRoleplayStatus.active,
        sessionId: response.sessionId,
        objective: response.objective,
        suggestedPrompts: response.suggestedPrompts,
        maxTurns: response.maxTurns,
        messages: [
          AiRoleplayMessage(role: 'assistant', text: response.openingMessage),
        ],
        clearError: true,
        isRateLimited: false,
        isUnavailable: false,
      );
    } on AiUnavailableFailure catch (failure) {
      if (!ref.mounted || gen != _sessionGen) return;
      state = state.copyWith(
        status: AiRoleplayStatus.error,
        errorMessage: failure.message,
        isUnavailable: true,
        isRateLimited: false,
      );
    } on RateLimitFailure catch (failure) {
      if (!ref.mounted || gen != _sessionGen) return;
      state = state.copyWith(
        status: AiRoleplayStatus.error,
        errorMessage: failure.message,
        isRateLimited: true,
        isUnavailable: false,
        isAuthRequired: false,
      );
    } on AuthFailure catch (failure) {
      if (!ref.mounted || gen != _sessionGen) return;
      state = state.copyWith(
        status: AiRoleplayStatus.error,
        errorMessage: failure.message,
        isAuthRequired: true,
        isRateLimited: false,
        isUnavailable: false,
      );
    } on AppFailure catch (failure) {
      if (!ref.mounted || gen != _sessionGen) return;
      state = state.copyWith(
        status: AiRoleplayStatus.error,
        errorMessage: failure.message,
        isRateLimited: false,
        isUnavailable: false,
      );
    } catch (_) {
      if (!ref.mounted || gen != _sessionGen) return;
      state = state.copyWith(
        status: AiRoleplayStatus.error,
        errorMessage:
            'Could not start the AI conversation right now. You can retry or '
            'use offline practice.',
      );
    }
  }

  Future<void> startListening() async {
    if (state.status != AiRoleplayStatus.active &&
        state.status != AiRoleplayStatus.error) {
      return;
    }
    if (state.sessionId == null) return;

    final sessionGen = _sessionGen;
    final listenGen = ++_listenGen;
    final speech = ref.read(speechRecognitionServiceProvider);
    final tts = ref.read(ttsServiceProvider);

    await tts.stop();
    if (!ref.mounted || sessionGen != _sessionGen || listenGen != _listenGen) {
      return;
    }

    state = state.copyWith(
      status: AiRoleplayStatus.listening,
      liveTranscript: '',
      clearError: true,
      isSpeakingTts: false,
      isRateLimited: false,
      isUnavailable: false,
    );

    try {
      await speech.initialize();
      if (!ref.mounted ||
          sessionGen != _sessionGen ||
          listenGen != _listenGen) {
        return;
      }

      var latestPartial = '';
      var completed = false;
      Future<void> finalize(String text) async {
        if (completed) return;
        completed = true;
        if (!ref.mounted ||
            sessionGen != _sessionGen ||
            listenGen != _listenGen) {
          return;
        }
        final trimmed = text.trim();
        if (trimmed.isEmpty) {
          state = state.copyWith(
            status: AiRoleplayStatus.active,
            liveTranscript: '',
            errorMessage:
                'No speech was recognized. Tap the mic to try again or type '
                'your response.',
          );
          return;
        }
        state = state.copyWith(
          status: AiRoleplayStatus.active,
          liveTranscript: trimmed,
          clearError: true,
        );
        await sendUserResponse(trimmed);
      }

      await speech.startListening(
        localeId: tts.activeLocale ?? 'en_US',
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 4),
        useDictationMode: true,
        onResult: (result) {
          if (!ref.mounted ||
              sessionGen != _sessionGen ||
              listenGen != _listenGen) {
            return;
          }
          final words = result.recognizedWords.trim();
          if (words.isNotEmpty) {
            latestPartial = words;
            state = state.copyWith(liveTranscript: words);
          }
          if (result.isFinal) {
            unawaited(finalize(words.isNotEmpty ? words : latestPartial));
          }
        },
        onError: (failure) {
          if (!ref.mounted ||
              sessionGen != _sessionGen ||
              listenGen != _listenGen ||
              completed) {
            return;
          }
          if (latestPartial.isNotEmpty) {
            unawaited(finalize(latestPartial));
            return;
          }
          completed = true;
          state = state.copyWith(
            status: AiRoleplayStatus.active,
            liveTranscript: '',
            errorMessage: failure.message,
          );
        },
        onStatus: (status) {
          if (!ref.mounted ||
              sessionGen != _sessionGen ||
              listenGen != _listenGen ||
              completed) {
            return;
          }
          if (status == SpeechRecognitionStatus.done) {
            unawaited(finalize(latestPartial));
          }
        },
      );
    } on AppFailure catch (failure) {
      if (!ref.mounted ||
          sessionGen != _sessionGen ||
          listenGen != _listenGen) {
        return;
      }
      state = state.copyWith(
        status: AiRoleplayStatus.active,
        liveTranscript: '',
        errorMessage: failure.message,
      );
    } catch (_) {
      if (!ref.mounted ||
          sessionGen != _sessionGen ||
          listenGen != _listenGen) {
        return;
      }
      state = state.copyWith(
        status: AiRoleplayStatus.active,
        liveTranscript: '',
        errorMessage:
            'Could not access speech recognition right now. You can type your '
            'reply instead.',
      );
    }
  }

  Future<void> stopListening() async {
    if (state.status != AiRoleplayStatus.listening) return;
    final partial = state.liveTranscript.trim();
    _listenGen++;
    await ref.read(speechRecognitionServiceProvider).stopListening();
    if (!ref.mounted) return;
    if (partial.isNotEmpty) {
      state = state.copyWith(status: AiRoleplayStatus.active);
      await sendUserResponse(partial);
    } else {
      state = state.copyWith(
        status: AiRoleplayStatus.active,
        liveTranscript: '',
        errorMessage:
            'No speech was captured yet. Try speaking again or type your '
            'response.',
      );
    }
  }

  Future<void> cancelListening() async {
    _listenGen++;
    await ref.read(speechRecognitionServiceProvider).cancelListening();
    if (!ref.mounted) return;
    if (state.status == AiRoleplayStatus.listening) {
      state = state.copyWith(
        status: AiRoleplayStatus.active,
        liveTranscript: '',
      );
    }
  }

  Future<void> sendUserResponse(String rawText) async {
    final text = rawText.trim();
    final sessionId = state.sessionId;
    if (text.isEmpty || sessionId == null || state.isBusy) return;

    final gen = _sessionGen;
    final historyBeforeSend = state.messages.map((m) => m.toTurn()).toList();
    final clientTurnId =
        'turn_${++_turnSeq}_${DateTime.now().microsecondsSinceEpoch}';

    state = state.copyWith(
      status: AiRoleplayStatus.sending,
      liveTranscript: '',
      pendingRetryText: text,
      clearError: true,
      isRateLimited: false,
      isUnavailable: false,
    );

    try {
      final response = await ref
          .read(aiBackendServiceProvider)
          .continueRoleplaySession(
            ContinueRoleplayRequest(
              sessionId: sessionId,
              scenario: state.scenario,
              level: state.level,
              userTranscript: text,
              clientTurnId: clientTurnId,
              history: historyBeforeSend,
              maxTurns: state.maxTurns,
            ),
          );
      if (!ref.mounted || gen != _sessionGen) return;

      final updatedMessages = [
        ...state.messages,
        AiRoleplayMessage(role: 'user', text: text),
        AiRoleplayMessage(
          role: 'assistant',
          text: response.assistantMessage,
          quickTip: response.quickTip,
        ),
      ];

      state = state.copyWith(
        status: AiRoleplayStatus.active,
        messages: updatedMessages,
        completedUserTurns: response.turnIndex,
        clearPendingRetry: true,
        canFinishEarly: true,
        clearError: true,
        isRateLimited: false,
        isUnavailable: false,
      );

      if (response.isComplete) {
        await finishSession();
      }
    } on AiUnavailableFailure catch (failure) {
      if (!ref.mounted || gen != _sessionGen) return;
      state = state.copyWith(
        status: AiRoleplayStatus.active,
        errorMessage: failure.message,
        isUnavailable: true,
      );
    } on RateLimitFailure catch (failure) {
      if (!ref.mounted || gen != _sessionGen) return;
      state = state.copyWith(
        status: AiRoleplayStatus.active,
        errorMessage: failure.message,
        isRateLimited: true,
      );
    } on AuthFailure catch (failure) {
      if (!ref.mounted || gen != _sessionGen) return;
      state = state.copyWith(
        status: AiRoleplayStatus.active,
        errorMessage: failure.message,
        isAuthRequired: true,
      );
    } on AppFailure catch (failure) {
      if (!ref.mounted || gen != _sessionGen) return;
      state = state.copyWith(
        status: AiRoleplayStatus.active,
        errorMessage: failure.message,
      );
    } catch (_) {
      if (!ref.mounted || gen != _sessionGen) return;
      state = state.copyWith(
        status: AiRoleplayStatus.active,
        errorMessage:
            'Could not send your response right now. Tap Retry to try again.',
      );
    }
  }

  Future<void> retryLastResponse() async {
    final pending = state.pendingRetryText;
    if (pending == null || pending.trim().isEmpty) return;
    await sendUserResponse(pending);
  }

  Future<void> finishSession() async {
    final sessionId = state.sessionId;
    if (sessionId == null || !state.hasUserTurn || state.isBusy) return;

    final gen = _sessionGen;
    _listenGen++;
    unawaited(ref.read(speechRecognitionServiceProvider).cancelListening());
    unawaited(ref.read(ttsServiceProvider).stop());

    state = state.copyWith(
      status: AiRoleplayStatus.completing,
      clearError: true,
      isRateLimited: false,
      isUnavailable: false,
    );

    try {
      final summary = await ref
          .read(aiBackendServiceProvider)
          .completeRoleplaySession(
            CompleteRoleplayRequest(
              sessionId: sessionId,
              scenario: state.scenario,
              level: state.level,
              history: state.messages.map((m) => m.toTurn()).toList(),
            ),
          );
      if (!ref.mounted || gen != _sessionGen) return;
      state = state.copyWith(
        status: AiRoleplayStatus.completed,
        summary: summary,
        clearPendingRetry: true,
        clearError: true,
      );
    } on RateLimitFailure catch (failure) {
      if (!ref.mounted || gen != _sessionGen) return;
      state = state.copyWith(
        status: AiRoleplayStatus.active,
        errorMessage: failure.message,
        isRateLimited: true,
      );
    } on AuthFailure catch (failure) {
      if (!ref.mounted || gen != _sessionGen) return;
      state = state.copyWith(
        status: AiRoleplayStatus.active,
        errorMessage: failure.message,
        isAuthRequired: true,
      );
    } on AppFailure catch (failure) {
      if (!ref.mounted || gen != _sessionGen) return;
      state = state.copyWith(
        status: AiRoleplayStatus.active,
        errorMessage: failure.message,
      );
    } catch (_) {
      if (!ref.mounted || gen != _sessionGen) return;
      state = state.copyWith(
        status: AiRoleplayStatus.active,
        errorMessage:
            'Could not generate the summary right now. Tap Finish to retry.',
      );
    }
  }

  Future<void> speakMessage(String text) async {
    if (state.status == AiRoleplayStatus.listening) {
      await cancelListening();
    }
    final tts = ref.read(ttsServiceProvider);
    state = state.copyWith(isSpeakingTts: true);
    try {
      await tts.speak(text);
    } catch (_) {
      // Keep UI calm; TTS errors shouldn't break the conversation.
    } finally {
      if (ref.mounted) {
        state = state.copyWith(isSpeakingTts: false);
      }
    }
  }

  Future<void> stopMedia() async {
    _listenGen++;
    await ref.read(speechRecognitionServiceProvider).cancelListening();
    await ref.read(ttsServiceProvider).stop();
    if (ref.mounted) {
      state = state.copyWith(isSpeakingTts: false);
    }
  }
}

final aiRoleplayControllerProvider =
    NotifierProvider<AiRoleplayController, AiRoleplayState>(
      AiRoleplayController.new,
    );
