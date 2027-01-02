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
  static const Duration _segmentListenFor = Duration(seconds: 60);
  static const Duration _segmentPauseFor = Duration(seconds: 6);
  static const Duration _maxTotalListenDuration = Duration(seconds: 90);
  static const Duration _segmentRestartDelay = Duration(milliseconds: 250);
  static const int _maxSegmentRestarts = 8;
  static const int _maxConsecutiveEmptyRestarts = 2;

  int _sessionGen = 0;
  int _listenGen = 0;
  int _segmentGen = 0;
  int _turnSeq = 0;
  bool _userRequestedStop = false;
  String _committedTranscript = '';
  String _currentSegmentPartial = '';
  int _segmentRestartCount = 0;
  int _consecutiveEmptyRestarts = 0;
  DateTime? _listenStartedAt;
  Timer? _restartTimer;

  void _cancelRestartTimer() {
    _restartTimer?.cancel();
    _restartTimer = null;
  }

  void _resetListeningBuffers() {
    _cancelRestartTimer();
    _userRequestedStop = false;
    _committedTranscript = '';
    _currentSegmentPartial = '';
    _segmentRestartCount = 0;
    _consecutiveEmptyRestarts = 0;
    _listenStartedAt = null;
  }

  @override
  AiRoleplayState build() {
    final speechService = ref.read(speechRecognitionServiceProvider);
    final ttsService = ref.read(ttsServiceProvider);
    ref.onDispose(() {
      _cancelRestartTimer();
      _sessionGen++;
      _listenGen++;
      _segmentGen++;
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
    _segmentGen++;
    _resetListeningBuffers();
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

  bool _canAutoRestartSegment({required bool segmentHadSpeech}) {
    if (_userRequestedStop) return false;
    final hasAnySpeech =
        segmentHadSpeech || _committedTranscript.trim().isNotEmpty;
    if (!hasAnySpeech) return false;
    if (_segmentRestartCount >= _maxSegmentRestarts) return false;
    final nextEmptyCount = segmentHadSpeech ? 0 : _consecutiveEmptyRestarts + 1;
    if (nextEmptyCount >= _maxConsecutiveEmptyRestarts) return false;
    final startedAt = _listenStartedAt;
    if (startedAt != null &&
        ref.read(clockProvider)().difference(startedAt) >=
            _maxTotalListenDuration) {
      return false;
    }
    return true;
  }

  Future<void> startListening() async {
    if (state.status != AiRoleplayStatus.active &&
        state.status != AiRoleplayStatus.error) {
      return;
    }
    if (state.sessionId == null) return;

    final sessionGen = _sessionGen;
    final listenGen = ++_listenGen;
    _segmentGen++;
    _resetListeningBuffers();
    _listenStartedAt = ref.read(clockProvider)();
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
      await _startSegment(
        sessionGen: sessionGen,
        listenGen: listenGen,
        segGen: ++_segmentGen,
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

  Future<void> _startSegment({
    required int sessionGen,
    required int listenGen,
    required int segGen,
  }) async {
    if (!ref.mounted ||
        _userRequestedStop ||
        sessionGen != _sessionGen ||
        listenGen != _listenGen ||
        segGen != _segmentGen ||
        state.status != AiRoleplayStatus.listening) {
      return;
    }
    final speech = ref.read(speechRecognitionServiceProvider);
    final tts = ref.read(ttsServiceProvider);
    var segmentDone = false;

    Future<void> finalizeNow(String text) async {
      if (segmentDone) return;
      segmentDone = true;
      _cancelRestartTimer();
      _segmentGen++;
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

    void handleSegmentEnd(String segmentWords, {required bool recoverable}) {
      if (segmentDone) return;
      segmentDone = true;
      if (!ref.mounted ||
          sessionGen != _sessionGen ||
          listenGen != _listenGen ||
          segGen != _segmentGen) {
        return;
      }
      final seg = segmentWords.trim().isNotEmpty
          ? segmentWords.trim()
          : _currentSegmentPartial.trim();
      final combined = appendTranscriptSegment(_committedTranscript, seg);

      if (recoverable &&
          _canAutoRestartSegment(segmentHadSpeech: seg.isNotEmpty)) {
        if (seg.isNotEmpty) {
          _committedTranscript = combined;
          _consecutiveEmptyRestarts = 0;
        } else {
          _consecutiveEmptyRestarts++;
        }
        _currentSegmentPartial = '';
        _segmentRestartCount++;
        final nextSegGen = ++_segmentGen;
        state = state.copyWith(
          status: AiRoleplayStatus.listening,
          liveTranscript: _committedTranscript,
          clearError: true,
        );
        _cancelRestartTimer();
        _restartTimer = Timer(_segmentRestartDelay, () {
          _restartTimer = null;
          unawaited(
            _startSegment(
              sessionGen: sessionGen,
              listenGen: listenGen,
              segGen: nextSegGen,
            ).catchError((_) {
              if (!ref.mounted ||
                  sessionGen != _sessionGen ||
                  listenGen != _listenGen ||
                  nextSegGen != _segmentGen) {
                return;
              }
              if (_committedTranscript.trim().isNotEmpty) {
                unawaited(finalizeNow(_committedTranscript));
              } else {
                state = state.copyWith(
                  status: AiRoleplayStatus.active,
                  liveTranscript: '',
                  errorMessage:
                      'Could not continue listening. Tap the mic to try again.',
                );
              }
            }),
          );
        });
        return;
      }

      unawaited(finalizeNow(combined));
    }

    await speech.startListening(
      localeId: tts.activeLocale ?? 'en_US',
      listenFor: _segmentListenFor,
      pauseFor: _segmentPauseFor,
      useDictationMode: true,
      onResult: (result) {
        if (!ref.mounted ||
            sessionGen != _sessionGen ||
            listenGen != _listenGen ||
            segGen != _segmentGen) {
          return;
        }
        final words = result.recognizedWords.trim();
        if (words.isNotEmpty) {
          _currentSegmentPartial = words;
          final combined = appendTranscriptSegment(_committedTranscript, words);
          state = state.copyWith(liveTranscript: combined);
        }
        if (result.isFinal) {
          handleSegmentEnd(words, recoverable: true);
        }
      },
      onError: (failure) {
        if (!ref.mounted ||
            sessionGen != _sessionGen ||
            listenGen != _listenGen ||
            segGen != _segmentGen ||
            segmentDone) {
          return;
        }
        final recoverable = failure.kind == SpeechRecognitionErrorKind.noSpeech;
        if (recoverable) {
          handleSegmentEnd(_currentSegmentPartial, recoverable: true);
          return;
        }
        final committed = _committedTranscript.trim();
        if (committed.isNotEmpty &&
            failure.kind != SpeechRecognitionErrorKind.permissionDenied &&
            failure.kind != SpeechRecognitionErrorKind.unavailable) {
          unawaited(finalizeNow(committed));
          return;
        }
        segmentDone = true;
        _cancelRestartTimer();
        _segmentGen++;
        state = state.copyWith(
          status: AiRoleplayStatus.active,
          liveTranscript: committed,
          errorMessage: failure.message,
        );
      },
      onStatus: (status) {
        if (!ref.mounted ||
            sessionGen != _sessionGen ||
            listenGen != _listenGen ||
            segGen != _segmentGen ||
            segmentDone) {
          return;
        }
        if (status == SpeechRecognitionStatus.done) {
          handleSegmentEnd(_currentSegmentPartial, recoverable: true);
        }
      },
    );
  }

  Future<void> stopListening() async {
    if (state.status != AiRoleplayStatus.listening) return;
    _userRequestedStop = true;
    _cancelRestartTimer();
    final combined = appendTranscriptSegment(
      appendTranscriptSegment(_committedTranscript, _currentSegmentPartial),
      state.liveTranscript,
    );
    _listenGen++;
    _segmentGen++;
    await ref.read(speechRecognitionServiceProvider).stopListening();
    if (!ref.mounted) return;
    _resetListeningBuffers();
    if (combined.isNotEmpty) {
      state = state.copyWith(status: AiRoleplayStatus.active);
      await sendUserResponse(combined);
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
    _userRequestedStop = true;
    _listenGen++;
    _segmentGen++;
    _resetListeningBuffers();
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
    _userRequestedStop = true;
    _listenGen++;
    _segmentGen++;
    _resetListeningBuffers();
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
    _userRequestedStop = true;
    _listenGen++;
    _segmentGen++;
    _resetListeningBuffers();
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
