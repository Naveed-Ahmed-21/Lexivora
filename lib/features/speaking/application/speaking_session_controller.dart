import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/services/speech_recognition_service.dart';
import '../../../core/services/tts_service.dart';
import '../../../core/utils/date_key.dart';
import '../../../shared/providers/app_providers.dart';
import '../../practice/domain/learning_level.dart';
import '../../vocabulary/domain/vocabulary_word.dart';
import '../domain/speaking_models.dart';
import 'speaking_providers.dart';

/// Explicit lifecycle phases for an active speaking practice session.
enum SpeakingSessionPhase {
  initial,
  ready,
  listening,
  processing,
  resultAvailable,
  permissionDenied,
  recognitionUnavailable,
  error,
  completed,
}

/// Immutable state snapshot for an active or completed speaking session.
class SpeakingSessionState {
  SpeakingSessionState({
    this.phase = SpeakingSessionPhase.initial,
    this.sessionId = '',
    this.exerciseType = SpeakingExerciseType.wordPronunciation,
    this.learningLevel = LearningLevel.intermediate,
    List<SpeakingExercise> exercises = const [],
    this.currentIndex = 0,
    this.partialTranscription = '',
    this.finalTranscription = '',
    this.comparison,
    this.retryCount = 0,
    List<SpeakingAttempt> sessionAttempts = const [],
    this.isSaving = false,
    this.isTtsPlaying = false,
    this.errorMessage,
    this.saveErrorMessage,
    this.ttsErrorMessage,
    this.currentAttemptSaved = false,
  }) : exercises = List<SpeakingExercise>.unmodifiable(exercises),
       sessionAttempts = List<SpeakingAttempt>.unmodifiable(sessionAttempts);

  final SpeakingSessionPhase phase;
  final String sessionId;
  final SpeakingExerciseType exerciseType;
  final LearningLevel learningLevel;
  final List<SpeakingExercise> exercises;
  final int currentIndex;
  final String partialTranscription;
  final String finalTranscription;
  final TranscriptionComparisonResult? comparison;
  final int retryCount;
  final List<SpeakingAttempt> sessionAttempts;
  final bool isSaving;
  final bool isTtsPlaying;
  final String? errorMessage;
  final String? saveErrorMessage;
  final String? ttsErrorMessage;
  final bool currentAttemptSaved;

  SpeakingExercise? get currentExercise {
    if (exercises.isEmpty ||
        currentIndex < 0 ||
        currentIndex >= exercises.length) {
      return null;
    }
    return exercises[currentIndex];
  }

  int get totalExercises => exercises.length;

  bool get isLastExercise =>
      exercises.isNotEmpty && currentIndex >= exercises.length - 1;

  bool get isBusyListening =>
      phase == SpeakingSessionPhase.listening ||
      phase == SpeakingSessionPhase.processing;

  double get progress {
    if (totalExercises == 0) return 0.0;
    if (phase == SpeakingSessionPhase.completed) return 1.0;
    return (sessionAttempts.length / totalExercises).clamp(0.0, 1.0);
  }

  int get matchedCount => sessionAttempts
      .where((attempt) => attempt.transcriptionMatched == true)
      .length;

  int get differsCount => sessionAttempts
      .where((attempt) => attempt.transcriptionMatched == false)
      .length;

  int get openEndedCount => sessionAttempts
      .where(
        (attempt) =>
            attempt.exerciseType == SpeakingExerciseType.conversation &&
            attempt.recognizedText.trim().isNotEmpty,
      )
      .length;

  int get emptyCount => sessionAttempts
      .where((attempt) => attempt.recognizedText.trim().isEmpty)
      .length;

  SpeakingSessionState copyWith({
    SpeakingSessionPhase? phase,
    String? sessionId,
    SpeakingExerciseType? exerciseType,
    LearningLevel? learningLevel,
    List<SpeakingExercise>? exercises,
    int? currentIndex,
    String? partialTranscription,
    String? finalTranscription,
    TranscriptionComparisonResult? comparison,
    bool clearComparison = false,
    int? retryCount,
    List<SpeakingAttempt>? sessionAttempts,
    bool? isSaving,
    bool? isTtsPlaying,
    String? errorMessage,
    bool clearError = false,
    String? saveErrorMessage,
    bool clearSaveError = false,
    String? ttsErrorMessage,
    bool clearTtsError = false,
    bool? currentAttemptSaved,
  }) {
    return SpeakingSessionState(
      phase: phase ?? this.phase,
      sessionId: sessionId ?? this.sessionId,
      exerciseType: exerciseType ?? this.exerciseType,
      learningLevel: learningLevel ?? this.learningLevel,
      exercises: exercises ?? this.exercises,
      currentIndex: currentIndex ?? this.currentIndex,
      partialTranscription: partialTranscription ?? this.partialTranscription,
      finalTranscription: finalTranscription ?? this.finalTranscription,
      comparison: clearComparison ? null : (comparison ?? this.comparison),
      retryCount: retryCount ?? this.retryCount,
      sessionAttempts: sessionAttempts ?? this.sessionAttempts,
      isSaving: isSaving ?? this.isSaving,
      isTtsPlaying: isTtsPlaying ?? this.isTtsPlaying,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      saveErrorMessage: clearSaveError
          ? null
          : (saveErrorMessage ?? this.saveErrorMessage),
      ttsErrorMessage: clearTtsError
          ? null
          : (ttsErrorMessage ?? this.ttsErrorMessage),
      currentAttemptSaved: currentAttemptSaved ?? this.currentAttemptSaved,
    );
  }
}

/// Manages active speaking exercises, TTS playback, speech recognition
/// lifecycle, honest transcript comparison, retries, and attempt persistence.
class SpeakingSessionController extends Notifier<SpeakingSessionState> {
  static final Random _secureRandom = Random.secure();
  static const Duration _processingTimeout = Duration(seconds: 5);

  int _sessionGeneration = 0;
  int _exerciseGeneration = 0;
  int _listenGeneration = 0;
  int _ttsGeneration = 0;
  int? _activeStartGeneration;
  int _latestStartAttemptGen = 0;
  Future<void>? _pendingTtsStop;
  String? _pendingAttemptId;
  Timer? _processingTimer;

  void _cancelProcessingTimer() {
    _processingTimer?.cancel();
    _processingTimer = null;
  }

  @override
  SpeakingSessionState build() {
    final speechService = ref.watch(speechRecognitionServiceProvider);
    final ttsService = ref.watch(ttsServiceProvider);
    ref.onDispose(() {
      _cancelProcessingTimer();
      _sessionGeneration++;
      _exerciseGeneration++;
      _listenGeneration++;
      _ttsGeneration++;
      _activeStartGeneration = null;
      final pendingStop = _pendingTtsStop;
      _pendingTtsStop = null;
      unawaited(speechService.cancelListening());
      unawaited(() async {
        if (pendingStop != null) {
          try {
            await pendingStop;
          } catch (_) {
            // Prior stop failures must not block disposal cleanup.
          }
        }
        try {
          await ttsService.stop();
        } catch (_) {
          // Ignore platform stop failures cleanly during disposal.
        }
      }());
    });
    return SpeakingSessionState();
  }

  static String _generateId(String prefix, DateTime now) {
    final buffer = StringBuffer('${prefix}_${now.microsecondsSinceEpoch}_');
    for (var i = 0; i < 16; i++) {
      buffer.write(
        _secureRandom.nextInt(256).toRadixString(16).padLeft(2, '0'),
      );
    }
    return buffer.toString();
  }

  /// Starts a multi-exercise speaking session for [type].
  Future<void> startSession({
    required SpeakingExerciseType type,
    required List<VocabularyWord> words,
    required LearningLevel preferredLevel,
    int maxCount = 5,
  }) async {
    final sessionGen = ++_sessionGeneration;
    _exerciseGeneration++;
    _pendingAttemptId = null;
    await cleanupActiveMedia();
    if (!ref.mounted || sessionGen != _sessionGeneration) return;

    final now = ref.read(clockProvider)();
    final dateKey = DateKey.fromLocalDate(now);
    final seedKey = 'speaking_${type.key}_${dateKey}_${preferredLevel.name}';
    final generator = ref.read(speakingExerciseGeneratorProvider);

    final exercises = switch (type) {
      SpeakingExerciseType.wordPronunciation => generator.generateWordExercises(
        words: words,
        preferredLevel: preferredLevel,
        seedKey: seedKey,
        maxCount: maxCount,
      ),
      SpeakingExerciseType.sentenceSpeaking =>
        generator.generateSentenceExercises(
          words: words,
          preferredLevel: preferredLevel,
          seedKey: seedKey,
          maxCount: maxCount,
        ),
      SpeakingExerciseType.conversation => generator.getConversationExercises(
        preferredLevel: preferredLevel,
        maxCount: maxCount,
      ),
    };

    if (exercises.isEmpty) {
      state = SpeakingSessionState(
        phase: SpeakingSessionPhase.error,
        exerciseType: type,
        learningLevel: preferredLevel,
        errorMessage: 'No speaking exercises are available for this category.',
      );
      return;
    }

    state = SpeakingSessionState(
      phase: SpeakingSessionPhase.ready,
      sessionId: _generateId('ss_${type.key}', now),
      exerciseType: type,
      learningLevel: preferredLevel,
      exercises: exercises,
    );
  }

  /// Starts a session focused on a single selected [exercise].
  Future<void> startSingleExercise(SpeakingExercise exercise) async {
    final sessionGen = ++_sessionGeneration;
    _exerciseGeneration++;
    _pendingAttemptId = null;
    await cleanupActiveMedia();
    if (!ref.mounted || sessionGen != _sessionGeneration) return;

    final now = ref.read(clockProvider)();
    state = SpeakingSessionState(
      phase: SpeakingSessionPhase.ready,
      sessionId: _generateId('ss_${exercise.type.key}', now),
      exerciseType: exercise.type,
      learningLevel: exercise.difficulty,
      exercises: [exercise],
    );
  }

  /// Plays or stops the reference pronunciation using the existing [TtsService].
  Future<void> toggleReferenceTts() async {
    final exercise = state.currentExercise;
    if (exercise == null) return;

    if (state.isTtsPlaying) {
      await stopReferenceTts();
      return;
    }

    final sessionGen = _sessionGeneration;
    // Never play TTS while the microphone is listening.
    if (state.isBusyListening) {
      await cancelListening();
      if (!ref.mounted || sessionGen != _sessionGeneration) return;
    }

    final gen = ++_ttsGeneration;
    state = state.copyWith(isTtsPlaying: true, clearTtsError: true);

    Future<void>? lastAwaited;
    while (true) {
      final pendingStop = _pendingTtsStop;
      if (pendingStop == null || identical(pendingStop, lastAwaited)) {
        break;
      }
      lastAwaited = pendingStop;
      try {
        await pendingStop;
      } catch (_) {
        // Prior stop failures are non-fatal if playback is still requested.
      }
      if (!ref.mounted ||
          sessionGen != _sessionGeneration ||
          gen != _ttsGeneration) {
        return;
      }
    }

    try {
      await ref.read(ttsServiceProvider).speak(exercise.ttsText);
      if (!ref.mounted ||
          sessionGen != _sessionGeneration ||
          gen != _ttsGeneration) {
        return;
      }
      state = state.copyWith(isTtsPlaying: false);
    } on AppFailure catch (failure) {
      if (!ref.mounted ||
          sessionGen != _sessionGeneration ||
          gen != _ttsGeneration) {
        return;
      }
      state = state.copyWith(
        isTtsPlaying: false,
        ttsErrorMessage: failure.message,
      );
    } catch (_) {
      if (!ref.mounted ||
          sessionGen != _sessionGeneration ||
          gen != _ttsGeneration) {
        return;
      }
      state = state.copyWith(
        isTtsPlaying: false,
        ttsErrorMessage: 'Unable to play reference speech right now.',
      );
    }
  }

  /// Enqueues a serialized TTS stop so overlapping stop calls execute strictly
  /// in FIFO order and failures never poison subsequent stops or playback.
  Future<void> _enqueueTtsStop(TtsService ttsService) {
    final previous = _pendingTtsStop;
    final stopFuture = () async {
      if (previous != null) {
        try {
          await previous;
        } catch (_) {
          // Prior stop failures must never block or poison subsequent stops.
        }
      }
      try {
        await ttsService.stop();
      } catch (_) {
        // Ignore platform stop failures cleanly so UI state and queue recover.
      }
    }();
    _pendingTtsStop = stopFuture;
    return stopFuture.whenComplete(() {
      if (identical(_pendingTtsStop, stopFuture)) {
        _pendingTtsStop = null;
      }
    });
  }

  /// Stops active reference TTS playback using the serialized stop queue so
  /// overlapping stops complete in order before any subsequent `speak()` starts.
  Future<void> stopReferenceTts() async {
    _ttsGeneration++;
    if (state.isTtsPlaying) {
      state = state.copyWith(isTtsPlaying: false);
    }
    await _enqueueTtsStop(ref.read(ttsServiceProvider));
  }

  /// Starts a single guarded speech-recognition listening session.
  Future<void> startListening() async {
    final exercise = state.currentExercise;
    if (exercise == null ||
        _activeStartGeneration != null ||
        state.isBusyListening ||
        state.isSaving ||
        state.phase == SpeakingSessionPhase.completed) {
      return;
    }

    final sessionGen = _sessionGeneration;
    final gen = ++_listenGeneration;
    _activeStartGeneration = gen;
    final service = ref.read(speechRecognitionServiceProvider);
    try {
      await stopReferenceTts();
      if (!ref.mounted ||
          sessionGen != _sessionGeneration ||
          gen != _listenGeneration) {
        return;
      }

      _pendingAttemptId = null;
      _latestStartAttemptGen = gen;
      state = state.copyWith(
        phase: SpeakingSessionPhase.listening,
        partialTranscription: '',
        finalTranscription: '',
        clearComparison: true,
        clearError: true,
        clearSaveError: true,
        clearTtsError: true,
        currentAttemptSaved: false,
      );

      await service.startListening(
        onResult: (event) => _handleResult(sessionGen, gen, exercise, event),
        onError: (event) => _handleError(sessionGen, gen, exercise, event),
        onStatus: (status) => _handleStatus(sessionGen, gen, exercise, status),
        listenFor: exercise.type == SpeakingExerciseType.conversation
            ? const Duration(seconds: 30)
            : const Duration(seconds: 15),
        pauseFor: exercise.type == SpeakingExerciseType.conversation
            ? const Duration(seconds: 4)
            : const Duration(seconds: 3),
      );
      if (!ref.mounted ||
          sessionGen != _sessionGeneration ||
          gen != _listenGeneration) {
        // Cancel only if no newer startListening() call has taken ownership of
        // the microphone.
        if (_latestStartAttemptGen == gen) {
          unawaited(service.cancelListening());
        }
        return;
      }
    } on SpeechRecognitionFailure catch (failure) {
      if (!ref.mounted ||
          sessionGen != _sessionGeneration ||
          gen != _listenGeneration) {
        return;
      }
      _applyFailure(failure);
    } on AppFailure catch (failure) {
      if (!ref.mounted ||
          sessionGen != _sessionGeneration ||
          gen != _listenGeneration) {
        return;
      }
      state = state.copyWith(
        phase: SpeakingSessionPhase.error,
        errorMessage: failure.message,
      );
    } catch (_) {
      if (!ref.mounted ||
          sessionGen != _sessionGeneration ||
          gen != _listenGeneration) {
        return;
      }
      state = state.copyWith(
        phase: SpeakingSessionPhase.error,
        errorMessage:
            'Speech recognition could not start right now. Please try again.',
      );
    } finally {
      if (_activeStartGeneration == gen) {
        _activeStartGeneration = null;
      }
    }
  }

  /// Stops active listening and awaits final transcription (or finalizes safely).
  Future<void> stopListening() async {
    if (state.phase != SpeakingSessionPhase.listening) return;

    state = state.copyWith(phase: SpeakingSessionPhase.processing);
    final sessionGen = _sessionGeneration;
    final gen = _listenGeneration;
    _cancelProcessingTimer();
    _processingTimer = Timer(_processingTimeout, () {
      if (!ref.mounted ||
          sessionGen != _sessionGeneration ||
          gen != _listenGeneration) {
        return;
      }
      if (state.phase == SpeakingSessionPhase.processing) {
        final exercise = state.currentExercise;
        if (exercise != null) {
          _finalizeTranscript(exercise, state.partialTranscription);
        }
      }
    });

    await ref.read(speechRecognitionServiceProvider).stopListening();

    if (!ref.mounted ||
        sessionGen != _sessionGeneration ||
        gen != _listenGeneration) {
      return;
    }
    // Stay in processing only until final result, done status, or bounded
    // timeout arrives.
    if (state.phase == SpeakingSessionPhase.processing &&
        !ref.read(speechRecognitionServiceProvider).isListening) {
      final exercise = state.currentExercise;
      if (exercise != null) {
        _finalizeTranscript(exercise, state.partialTranscription);
      }
    }
  }

  /// Cancels active listening immediately and returns to `ready`.
  Future<void> cancelListening() async {
    final sessionGen = _sessionGeneration;
    _cancelProcessingTimer();
    final listenGen = ++_listenGeneration;
    _activeStartGeneration = null;
    await ref.read(speechRecognitionServiceProvider).cancelListening();
    if (!ref.mounted ||
        sessionGen != _sessionGeneration ||
        listenGen != _listenGeneration) {
      return;
    }
    if (state.phase == SpeakingSessionPhase.listening ||
        state.phase == SpeakingSessionPhase.processing) {
      state = state.copyWith(
        phase: SpeakingSessionPhase.ready,
        partialTranscription: '',
        finalTranscription: '',
        clearComparison: true,
        clearError: true,
      );
    }
  }

  /// Clears current result/error and increments retry count for the active item.
  ///
  /// Ignored while an attempt save is in flight so a retry cannot reset or
  /// corrupt a pending persistence operation.
  Future<void> retryCurrent() async {
    if (state.isSaving ||
        state.currentExercise == null ||
        state.phase == SpeakingSessionPhase.completed) {
      return;
    }

    final sessionGen = _sessionGeneration;
    final exerciseGen = ++_exerciseGeneration;
    _cancelProcessingTimer();
    final listenGen = ++_listenGeneration;
    _activeStartGeneration = null;
    _pendingAttemptId = null;
    await ref.read(speechRecognitionServiceProvider).cancelListening();
    if (!ref.mounted ||
        sessionGen != _sessionGeneration ||
        exerciseGen != _exerciseGeneration ||
        listenGen != _listenGeneration) {
      return;
    }
    await stopReferenceTts();
    if (!ref.mounted ||
        sessionGen != _sessionGeneration ||
        exerciseGen != _exerciseGeneration ||
        listenGen != _listenGeneration) {
      return;
    }
    if (state.isSaving ||
        state.currentExercise == null ||
        state.phase == SpeakingSessionPhase.completed) {
      return;
    }

    state = state.copyWith(
      phase: SpeakingSessionPhase.ready,
      partialTranscription: '',
      finalTranscription: '',
      clearComparison: true,
      clearError: true,
      clearSaveError: true,
      retryCount: state.retryCount + 1,
      currentAttemptSaved: false,
    );
  }

  /// Saves the current result and advances to the next exercise (or completes
  /// the session on the last item).
  ///
  /// If a new session starts while the write is in flight, the persisted write
  /// is not rolled back, and this continuation will not mutate the new session.
  Future<bool> saveAndContinue() async {
    final exercise = state.currentExercise;
    final comparison = state.comparison;
    if (exercise == null ||
        comparison == null ||
        state.isSaving ||
        state.phase != SpeakingSessionPhase.resultAvailable) {
      return false;
    }

    if (state.currentAttemptSaved) {
      _advanceOrComplete();
      return true;
    }

    state = state.copyWith(isSaving: true, clearSaveError: true);

    final now = ref.read(clockProvider)();
    final attemptId = _pendingAttemptId ??= _generateId(
      'sa_${exercise.type.key}',
      now,
    );
    final attempt = SpeakingAttempt(
      attemptId: attemptId,
      exerciseId: exercise.id,
      exerciseType: exercise.type,
      learningLevel: exercise.difficulty,
      expectedText: exercise.targetText,
      recognizedText: state.finalTranscription.trim(),
      timestamp: now,
      transcriptionMatched: comparison.transcriptionMatched,
      completed: true,
      sessionId: state.sessionId,
      wordId: exercise.wordId,
      retryCount: state.retryCount,
    );

    final sessionGen = _sessionGeneration;
    final exerciseGen = _exerciseGeneration;
    try {
      await ref.read(speakingAttemptsProvider.notifier).saveAttempt(attempt);
      if (!ref.mounted ||
          sessionGen != _sessionGeneration ||
          exerciseGen != _exerciseGeneration) {
        return true;
      }
      state = state.copyWith(
        isSaving: false,
        currentAttemptSaved: true,
        sessionAttempts: [...state.sessionAttempts, attempt],
        clearSaveError: true,
      );
      _advanceOrComplete();
      return true;
    } on AppFailure catch (failure) {
      if (!ref.mounted ||
          sessionGen != _sessionGeneration ||
          exerciseGen != _exerciseGeneration) {
        return false;
      }
      state = state.copyWith(
        isSaving: false,
        saveErrorMessage: failure.message,
      );
      return false;
    } catch (_) {
      if (!ref.mounted ||
          sessionGen != _sessionGeneration ||
          exerciseGen != _exerciseGeneration) {
        return false;
      }
      state = state.copyWith(
        isSaving: false,
        saveErrorMessage: 'Could not save speaking progress. Please try again.',
      );
      return false;
    }
  }

  /// Stops both microphone recognition and TTS playback cleanly.
  Future<void> cleanupActiveMedia() async {
    final sessionGen = _sessionGeneration;
    _cancelProcessingTimer();
    final listenGen = ++_listenGeneration;
    final ttsGen = ++_ttsGeneration;
    _activeStartGeneration = null;
    await ref.read(speechRecognitionServiceProvider).cancelListening();
    if (!ref.mounted ||
        sessionGen != _sessionGeneration ||
        ttsGen != _ttsGeneration) {
      return;
    }
    await _enqueueTtsStop(ref.read(ttsServiceProvider));
    if (!ref.mounted ||
        sessionGen != _sessionGeneration ||
        listenGen != _listenGeneration ||
        ttsGen != _ttsGeneration) {
      return;
    }
    if (state.isTtsPlaying) {
      state = state.copyWith(isTtsPlaying: false);
    }
  }

  void _advanceOrComplete() {
    _exerciseGeneration++;
    _pendingAttemptId = null;
    if (state.isLastExercise) {
      state = state.copyWith(
        phase: SpeakingSessionPhase.completed,
        clearError: true,
        clearSaveError: true,
      );
      return;
    }

    state = state.copyWith(
      phase: SpeakingSessionPhase.ready,
      currentIndex: state.currentIndex + 1,
      partialTranscription: '',
      finalTranscription: '',
      clearComparison: true,
      retryCount: 0,
      clearError: true,
      clearSaveError: true,
      currentAttemptSaved: false,
    );
  }

  void _handleResult(
    int sessionGen,
    int gen,
    SpeakingExercise exercise,
    SpeechRecognitionResultEvent event,
  ) {
    if (!ref.mounted ||
        sessionGen != _sessionGeneration ||
        gen != _listenGeneration) {
      return;
    }

    if (event.isFinal) {
      _finalizeTranscript(exercise, event.recognizedWords);
      return;
    }

    state = state.copyWith(
      phase: state.phase == SpeakingSessionPhase.processing
          ? SpeakingSessionPhase.processing
          : SpeakingSessionPhase.listening,
      partialTranscription: event.recognizedWords,
    );
  }

  void _handleError(
    int sessionGen,
    int gen,
    SpeakingExercise exercise,
    SpeechRecognitionErrorEvent event,
  ) {
    if (!ref.mounted ||
        sessionGen != _sessionGeneration ||
        gen != _listenGeneration) {
      return;
    }
    _cancelProcessingTimer();

    // Empty / no-match speech is an honest result state, not a crash.
    if (event.kind == SpeechRecognitionErrorKind.noSpeech) {
      _finalizeTranscript(exercise, '');
      return;
    }

    final phase = switch (event.kind) {
      SpeechRecognitionErrorKind.permissionDenied =>
        SpeakingSessionPhase.permissionDenied,
      SpeechRecognitionErrorKind.unavailable =>
        SpeakingSessionPhase.recognitionUnavailable,
      _ => SpeakingSessionPhase.error,
    };

    state = state.copyWith(
      phase: phase,
      errorMessage: event.message,
      clearComparison: true,
    );
  }

  void _handleStatus(
    int sessionGen,
    int gen,
    SpeakingExercise exercise,
    SpeechRecognitionStatus status,
  ) {
    if (!ref.mounted ||
        sessionGen != _sessionGeneration ||
        gen != _listenGeneration) {
      return;
    }

    if (status == SpeechRecognitionStatus.done &&
        (state.phase == SpeakingSessionPhase.listening ||
            state.phase == SpeakingSessionPhase.processing)) {
      final candidate = state.finalTranscription.trim().isNotEmpty
          ? state.finalTranscription
          : state.partialTranscription;
      _finalizeTranscript(exercise, candidate);
    }
  }

  void _finalizeTranscript(SpeakingExercise exercise, String transcript) {
    _cancelProcessingTimer();
    final trimmed = transcript.trim();
    final comparator = ref.read(transcriptionComparatorProvider);
    final comparison = comparator.compare(
      expected: exercise.targetText,
      recognized: trimmed,
      type: exercise.type,
    );

    state = state.copyWith(
      phase: SpeakingSessionPhase.resultAvailable,
      partialTranscription: trimmed,
      finalTranscription: trimmed,
      comparison: comparison,
      clearError: true,
    );
  }

  void _applyFailure(SpeechRecognitionFailure failure) {
    final phase = switch (failure.kind) {
      SpeechRecognitionErrorKind.permissionDenied =>
        SpeakingSessionPhase.permissionDenied,
      SpeechRecognitionErrorKind.unavailable =>
        SpeakingSessionPhase.recognitionUnavailable,
      _ => SpeakingSessionPhase.error,
    };
    state = state.copyWith(
      phase: phase,
      errorMessage: failure.message,
      clearComparison: true,
    );
  }
}
