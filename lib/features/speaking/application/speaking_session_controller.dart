import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/services/speech_recognition_service.dart';
import '../../../core/services/tts_service.dart';
import '../../../core/utils/date_key.dart';
import '../../../shared/providers/app_providers.dart';
import '../../practice/application/achievement_providers.dart';
import '../../practice/application/streak_challenge_providers.dart';
import '../../practice/application/vocabulary_exposure_providers.dart';
import '../../practice/domain/achievements_and_weekly.dart';
import '../../practice/domain/learning_level.dart';
import '../../practice/domain/vocabulary_exposure.dart';
import '../../vocabulary/domain/vocabulary_word.dart';
import '../domain/speaking_feedback.dart';
import '../domain/speaking_models.dart';
import '../domain/structured_speaking_mode.dart';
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

/// Identifies which reference audio control owns active TTS playback within
/// a speaking session.
enum SpeakingPlaybackSource { sentence, targetWord }

/// Explicit reason a speaking recognition attempt finished.
enum RecognitionCompletionReason {
  none,
  finalResult,
  partialFallback,
  noSpeech,
}

/// Immutable state snapshot for an active or completed speaking session.
class SpeakingSessionState {
  SpeakingSessionState({
    this.phase = SpeakingSessionPhase.initial,
    this.sessionId = '',
    this.exerciseType = SpeakingExerciseType.wordPronunciation,
    this.structuredMode,
    this.learningLevel = LearningLevel.intermediate,
    List<SpeakingExercise> exercises = const [],
    this.currentIndex = 0,
    this.partialTranscription = '',
    this.finalTranscription = '',
    this.receivedFinalResult = false,
    this.usedPartialFallback = false,
    this.completionReason = RecognitionCompletionReason.none,
    this.comparison,
    this.feedback,
    this.listeningDuration,
    this.elapsedListeningSeconds = 0,
    this.retryCount = 0,
    List<SpeakingAttempt> sessionAttempts = const [],
    this.isSaving = false,
    this.activePlayback,
    this.errorMessage,
    this.saveErrorMessage,
    this.ttsErrorMessage,
    this.currentAttemptSaved = false,
  }) : exercises = List<SpeakingExercise>.unmodifiable(exercises),
       sessionAttempts = List<SpeakingAttempt>.unmodifiable(sessionAttempts);

  final SpeakingSessionPhase phase;
  final String sessionId;
  final SpeakingExerciseType exerciseType;
  final StructuredSpeakingMode? structuredMode;
  final LearningLevel learningLevel;
  final List<SpeakingExercise> exercises;
  final int currentIndex;
  final String partialTranscription;
  final String finalTranscription;
  final bool receivedFinalResult;
  final bool usedPartialFallback;
  final RecognitionCompletionReason completionReason;
  final TranscriptionComparisonResult? comparison;
  final SpeakingFeedback? feedback;
  final Duration? listeningDuration;
  final int elapsedListeningSeconds;
  final int retryCount;
  final List<SpeakingAttempt> sessionAttempts;
  final bool isSaving;
  final SpeakingPlaybackSource? activePlayback;
  final String? errorMessage;
  final String? saveErrorMessage;
  final String? ttsErrorMessage;
  final bool currentAttemptSaved;

  /// Whether any reference TTS audio is currently active.
  bool get isTtsPlaying => activePlayback != null;

  /// Whether sentence/sample reference audio is currently active.
  bool get isSentenceTtsPlaying =>
      activePlayback == SpeakingPlaybackSource.sentence;

  /// Whether target-word reference audio is currently active.
  bool get isTargetWordTtsPlaying =>
      activePlayback == SpeakingPlaybackSource.targetWord;

  SpeakingExercise? get currentExercise {
    if (exercises.isEmpty ||
        currentIndex < 0 ||
        currentIndex >= exercises.length) {
      return null;
    }
    return exercises[currentIndex];
  }

  int get totalExercises => exercises.length;

  int? get activeTargetDurationSeconds =>
      currentExercise?.targetDurationSeconds;

  bool get isTimedOneMinuteExercise =>
      currentExercise?.structuredMode ==
          StructuredSpeakingMode.oneMinuteSpeaking &&
      activeTargetDurationSeconds != null;

  int? get remainingTargetSeconds {
    final target = activeTargetDurationSeconds;
    if (target == null) return null;
    final rem = target - elapsedListeningSeconds;
    return rem < 0 ? 0 : rem;
  }

  /// Whether active listening duration reached the exercise's target duration.
  /// Never claims continuous speech for the entire interval.
  bool get targetReached {
    final target = activeTargetDurationSeconds;
    if (target == null || target <= 0) return false;
    final measured = listeningDuration;
    if (measured != null && measured.inSeconds >= target) return true;
    return elapsedListeningSeconds >= target;
  }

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
    StructuredSpeakingMode? structuredMode,
    bool clearStructuredMode = false,
    LearningLevel? learningLevel,
    List<SpeakingExercise>? exercises,
    int? currentIndex,
    String? partialTranscription,
    String? finalTranscription,
    bool? receivedFinalResult,
    bool? usedPartialFallback,
    RecognitionCompletionReason? completionReason,
    TranscriptionComparisonResult? comparison,
    bool clearComparison = false,
    SpeakingFeedback? feedback,
    bool clearFeedback = false,
    Duration? listeningDuration,
    bool clearListeningDuration = false,
    int? elapsedListeningSeconds,
    int? retryCount,
    List<SpeakingAttempt>? sessionAttempts,
    bool? isSaving,
    SpeakingPlaybackSource? activePlayback,
    bool clearActivePlayback = false,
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
      structuredMode: clearStructuredMode
          ? null
          : (structuredMode ?? this.structuredMode),
      learningLevel: learningLevel ?? this.learningLevel,
      exercises: exercises ?? this.exercises,
      currentIndex: currentIndex ?? this.currentIndex,
      partialTranscription: partialTranscription ?? this.partialTranscription,
      finalTranscription: finalTranscription ?? this.finalTranscription,
      receivedFinalResult: receivedFinalResult ?? this.receivedFinalResult,
      usedPartialFallback: usedPartialFallback ?? this.usedPartialFallback,
      completionReason: completionReason ?? this.completionReason,
      comparison: clearComparison ? null : (comparison ?? this.comparison),
      feedback: clearFeedback ? null : (feedback ?? this.feedback),
      listeningDuration: clearListeningDuration
          ? null
          : (listeningDuration ?? this.listeningDuration),
      elapsedListeningSeconds:
          elapsedListeningSeconds ?? this.elapsedListeningSeconds,
      retryCount: retryCount ?? this.retryCount,
      sessionAttempts: sessionAttempts ?? this.sessionAttempts,
      isSaving: isSaving ?? this.isSaving,
      activePlayback: clearActivePlayback
          ? null
          : (activePlayback ?? this.activePlayback),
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
  static const Duration _doneGraceWindow = Duration(milliseconds: 600);
  static const Duration _segmentRestartDelay = Duration(milliseconds: 250);
  static const int _maxSentenceRestarts = 3;
  static const int _maxConversationRestarts = 10;
  static const int _maxConsecutiveEmptyRestarts = 2;
  static const Duration _maxSentenceTotalDuration = Duration(seconds: 45);
  static const Duration _maxConversationTotalDuration = Duration(seconds: 90);

  int _sessionGeneration = 0;
  int _sessionSeedCounter = 0;
  int _exerciseGeneration = 0;
  int _listenGeneration = 0;
  int _segmentGeneration = 0;
  int _ttsGeneration = 0;
  int? _activeStartGeneration;
  int _latestStartAttemptGen = 0;
  Future<void>? _pendingTtsStop;
  String? _pendingAttemptId;
  String _committedTranscript = '';
  String _currentSegmentPartial = '';
  int _segmentRestartCount = 0;
  int _consecutiveEmptyRestarts = 0;
  bool _userRequestedStop = false;
  Duration _activeSegmentListenFor = const Duration(seconds: 25);
  Duration _activeSegmentPauseFor = const Duration(seconds: 5);
  DateTime? _listenStartedAt;
  Duration? _stoppedListeningDuration;
  Timer? _processingTimer;
  Timer? _targetProgressTimer;
  Timer? _restartTimer;

  void _cancelRestartTimer() {
    _restartTimer?.cancel();
    _restartTimer = null;
  }

  void _cancelTargetProgressTimer() {
    _targetProgressTimer?.cancel();
    _targetProgressTimer = null;
  }

  void _resetListeningTimer() {
    _cancelRestartTimer();
    _cancelTargetProgressTimer();
    _listenStartedAt = null;
    _stoppedListeningDuration = null;
    _committedTranscript = '';
    _currentSegmentPartial = '';
    _segmentRestartCount = 0;
    _consecutiveEmptyRestarts = 0;
    _userRequestedStop = false;
  }

  void _markListeningStartedIfNeeded(int sessionGen, int exerciseGen, int gen) {
    final alreadyStarted = _listenStartedAt != null;
    _listenStartedAt ??= ref.read(clockProvider)();
    if (!alreadyStarted &&
        state.isTimedOneMinuteExercise &&
        state.phase == SpeakingSessionPhase.listening) {
      _cancelTargetProgressTimer();
      _targetProgressTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!ref.mounted ||
            sessionGen != _sessionGeneration ||
            exerciseGen != _exerciseGeneration ||
            gen != _listenGeneration ||
            state.phase != SpeakingSessionPhase.listening) {
          _cancelTargetProgressTimer();
          return;
        }
        final startedAt = _listenStartedAt;
        if (startedAt == null) return;
        final elapsed = ref.read(clockProvider)().difference(startedAt);
        final seconds = elapsed.isNegative ? 0 : elapsed.inSeconds;
        if (seconds != state.elapsedListeningSeconds) {
          state = state.copyWith(elapsedListeningSeconds: seconds);
        }
      });
    }
  }

  Duration? _captureElapsedListeningDuration() {
    if (_stoppedListeningDuration != null) {
      return _stoppedListeningDuration! > Duration.zero
          ? _stoppedListeningDuration
          : null;
    }
    final startedAt = _listenStartedAt;
    if (startedAt == null) return null;
    final elapsed = ref.read(clockProvider)().difference(startedAt);
    return elapsed > Duration.zero ? elapsed : null;
  }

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
      _resetListeningTimer();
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
    _resetListeningTimer();
    await cleanupActiveMedia();
    if (!ref.mounted || sessionGen != _sessionGeneration) return;

    final now = ref.read(clockProvider)();
    final dateKey = DateKey.fromLocalDate(now);
    final seedNonce =
        '${++_sessionSeedCounter}_${_secureRandom.nextInt(1 << 20)}';
    final seedKey =
        'speaking_${type.key}_${dateKey}_${preferredLevel.name}_$seedNonce';
    final generator = ref.read(speakingExerciseGeneratorProvider);
    final exposureNotifier = ref.read(vocabularyExposureProvider.notifier);
    final exposureRecords = ref.read(vocabularyExposureProvider);
    final dueWordIds = exposureNotifier.readDueOrOverdueWordIds();

    final exercises = switch (type) {
      SpeakingExerciseType.wordPronunciation => generator.generateWordExercises(
        words: words,
        preferredLevel: preferredLevel,
        seedKey: seedKey,
        maxCount: maxCount,
        exposureRecords: exposureRecords,
        now: now,
        dueWordIds: dueWordIds,
      ),
      SpeakingExerciseType.sentenceSpeaking =>
        generator.generateSentenceExercises(
          words: words,
          preferredLevel: preferredLevel,
          seedKey: seedKey,
          maxCount: maxCount,
          exposureRecords: exposureRecords,
          now: now,
          dueWordIds: dueWordIds,
        ),
      SpeakingExerciseType.conversation => generator.getConversationExercises(
        preferredLevel: preferredLevel,
        maxCount: maxCount,
        seedKey: seedKey,
        exposureRecords: exposureRecords,
        now: now,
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

    final sessionId = _generateId('ss_${type.key}', now);
    final exposureActivity = _exposureActivityFor(type);
    exposureNotifier.recordSessionStarted(
      itemIds: exercises.map((e) => e.wordId ?? e.id),
      activityType: exposureActivity,
      now: now,
      sessionId: sessionId,
    );

    state = SpeakingSessionState(
      phase: SpeakingSessionPhase.ready,
      sessionId: sessionId,
      exerciseType: type,
      learningLevel: preferredLevel,
      exercises: exercises,
    );
  }

  static ExposureActivityType _exposureActivityFor(SpeakingExerciseType type) {
    return switch (type) {
      SpeakingExerciseType.wordPronunciation =>
        ExposureActivityType.wordPronunciation,
      SpeakingExerciseType.sentenceSpeaking =>
        ExposureActivityType.sentenceSpeaking,
      SpeakingExerciseType.conversation => ExposureActivityType.conversation,
    };
  }

  /// Starts a session for a curated [StructuredSpeakingMode] reusing the exact
  /// same recognition lifecycle, exposure tracking, feedback, and persistence.
  Future<void> startStructuredSession({
    required StructuredSpeakingMode mode,
    required LearningLevel preferredLevel,
    LearningLevel? levelFilter,
    int maxCount = 5,
  }) async {
    final sessionGen = ++_sessionGeneration;
    _exerciseGeneration++;
    _pendingAttemptId = null;
    _resetListeningTimer();
    await cleanupActiveMedia();
    if (!ref.mounted || sessionGen != _sessionGeneration) return;

    final now = ref.read(clockProvider)();
    final dateKey = DateKey.fromLocalDate(now);
    final seedNonce =
        '${++_sessionSeedCounter}_${_secureRandom.nextInt(1 << 20)}';
    final seedKey =
        'structured_${mode.key}_${dateKey}_${preferredLevel.name}_$seedNonce';
    final generator = ref.read(speakingExerciseGeneratorProvider);
    final exposureNotifier = ref.read(vocabularyExposureProvider.notifier);
    final exposureRecords = ref.read(vocabularyExposureProvider);

    final exercises = generator.getStructuredExercises(
      mode: mode,
      preferredLevel: preferredLevel,
      levelFilter: levelFilter,
      maxCount: maxCount,
      seedKey: seedKey,
      exposureRecords: exposureRecords,
      now: now,
    );

    if (exercises.isEmpty) {
      state = SpeakingSessionState(
        phase: SpeakingSessionPhase.error,
        exerciseType: SpeakingExerciseType.conversation,
        structuredMode: mode,
        learningLevel: levelFilter ?? preferredLevel,
        errorMessage: 'No speaking exercises are available for this mode.',
      );
      return;
    }

    final sessionId = _generateId('ss_${mode.key}', now);
    exposureNotifier.recordSessionStarted(
      itemIds: exercises.map((e) => e.id),
      activityType: ExposureActivityType.conversation,
      now: now,
      sessionId: sessionId,
    );

    state = SpeakingSessionState(
      phase: SpeakingSessionPhase.ready,
      sessionId: sessionId,
      exerciseType: SpeakingExerciseType.conversation,
      structuredMode: mode,
      learningLevel: levelFilter ?? preferredLevel,
      exercises: exercises,
    );
  }

  /// Starts a session focused on a single selected [exercise].
  Future<void> startSingleExercise(SpeakingExercise exercise) async {
    final sessionGen = ++_sessionGeneration;
    _exerciseGeneration++;
    _pendingAttemptId = null;
    _resetListeningTimer();
    await cleanupActiveMedia();
    if (!ref.mounted || sessionGen != _sessionGeneration) return;

    final now = ref.read(clockProvider)();
    final sessionId = _generateId(
      'ss_${exercise.structuredMode?.key ?? exercise.type.key}',
      now,
    );
    ref
        .read(vocabularyExposureProvider.notifier)
        .recordSessionStarted(
          itemIds: [exercise.wordId ?? exercise.id],
          activityType: _exposureActivityFor(exercise.type),
          now: now,
          sessionId: sessionId,
        );
    state = SpeakingSessionState(
      phase: SpeakingSessionPhase.ready,
      sessionId: sessionId,
      exerciseType: exercise.type,
      structuredMode: exercise.structuredMode,
      learningLevel: exercise.difficulty,
      exercises: [exercise],
    );
  }

  /// Plays, switches, or stops reference pronunciation using the existing
  /// [TtsService] under a single active playback identity.
  Future<void> toggleReferenceTts({
    SpeakingPlaybackSource? source,
    String? overrideText,
  }) async {
    final exercise = state.currentExercise;
    if (exercise == null) return;
    final textToSpeak = (overrideText ?? exercise.ttsText).trim();
    if (textToSpeak.isEmpty) return;

    final effectiveSource =
        source ??
        (overrideText != null
            ? SpeakingPlaybackSource.targetWord
            : (exercise.type == SpeakingExerciseType.wordPronunciation
                  ? SpeakingPlaybackSource.targetWord
                  : SpeakingPlaybackSource.sentence));

    // Tapping the currently active control stops its playback.
    if (state.activePlayback == effectiveSource) {
      await stopReferenceTts();
      return;
    }

    final sessionGen = _sessionGeneration;
    // Never play TTS while the microphone is listening.
    if (state.isBusyListening) {
      await cancelListening();
      if (!ref.mounted || sessionGen != _sessionGeneration) return;
    }

    final previousActive = state.activePlayback;
    final ttsService = ref.read(ttsServiceProvider);
    final gen = ++_ttsGeneration;
    state = state.copyWith(
      activePlayback: effectiveSource,
      clearTtsError: true,
    );

    if (previousActive != null) {
      // Stop the previously active playback request before starting the new one.
      await _enqueueTtsStop(ttsService);
      if (!ref.mounted ||
          sessionGen != _sessionGeneration ||
          gen != _ttsGeneration) {
        return;
      }
    } else {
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
    }

    try {
      await ttsService.speak(textToSpeak);
      if (!ref.mounted ||
          sessionGen != _sessionGeneration ||
          gen != _ttsGeneration) {
        return;
      }
      state = state.copyWith(clearActivePlayback: true);
    } on AppFailure catch (failure) {
      if (!ref.mounted ||
          sessionGen != _sessionGeneration ||
          gen != _ttsGeneration) {
        return;
      }
      state = state.copyWith(
        clearActivePlayback: true,
        ttsErrorMessage: failure.message,
      );
    } catch (_) {
      if (!ref.mounted ||
          sessionGen != _sessionGeneration ||
          gen != _ttsGeneration) {
        return;
      }
      state = state.copyWith(
        clearActivePlayback: true,
        ttsErrorMessage: 'Unable to play reference speech right now.',
      );
    }
  }

  /// Stops active reference TTS and invalidates in-flight callbacks when the
  /// owning screen is disposed without mutating Riverpod state synchronously
  /// during widget unmount.
  void handleScreenDisposed(TtsService ttsService) {
    final gen = ++_ttsGeneration;
    unawaited(_enqueueTtsStop(ttsService));
    Future<void>.microtask(() {
      if (!ref.mounted || gen != _ttsGeneration) return;
      if (state.activePlayback != null) {
        state = state.copyWith(clearActivePlayback: true);
      }
    });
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
    if (state.activePlayback != null) {
      state = state.copyWith(clearActivePlayback: true);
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
    final exerciseGen = _exerciseGeneration;
    final gen = ++_listenGeneration;
    _activeStartGeneration = gen;
    final service = ref.read(speechRecognitionServiceProvider);
    try {
      await stopReferenceTts();
      if (!ref.mounted ||
          sessionGen != _sessionGeneration ||
          exerciseGen != _exerciseGeneration ||
          gen != _listenGeneration) {
        return;
      }

      _pendingAttemptId = null;
      _resetListeningTimer();
      _latestStartAttemptGen = gen;
      state = state.copyWith(
        phase: SpeakingSessionPhase.listening,
        partialTranscription: '',
        finalTranscription: '',
        receivedFinalResult: false,
        usedPartialFallback: false,
        completionReason: RecognitionCompletionReason.none,
        clearComparison: true,
        clearFeedback: true,
        clearListeningDuration: true,
        elapsedListeningSeconds: 0,
        clearError: true,
        clearSaveError: true,
        clearTtsError: true,
        currentAttemptSaved: false,
      );

      final isOneMinute =
          exercise.structuredMode == StructuredSpeakingMode.oneMinuteSpeaking;
      final listenFor = isOneMinute
          ? const Duration(seconds: 75)
          : switch (exercise.type) {
              SpeakingExerciseType.wordPronunciation => const Duration(
                seconds: 25,
              ),
              SpeakingExerciseType.conversation => const Duration(seconds: 60),
              SpeakingExerciseType.sentenceSpeaking => const Duration(
                seconds: 45,
              ),
            };
      final pauseFor = isOneMinute
          ? const Duration(seconds: 6)
          : switch (exercise.type) {
              SpeakingExerciseType.wordPronunciation => const Duration(
                seconds: 5,
              ),
              SpeakingExerciseType.conversation => const Duration(seconds: 6),
              SpeakingExerciseType.sentenceSpeaking => const Duration(
                seconds: 5,
              ),
            };
      _activeSegmentListenFor = listenFor;
      _activeSegmentPauseFor = pauseFor;
      final segGen = ++_segmentGeneration;

      await service.startListening(
        onResult: (event) => _handleResult(
          sessionGen,
          exerciseGen,
          gen,
          segGen,
          exercise,
          event,
        ),
        onError: (event) =>
            _handleError(sessionGen, exerciseGen, gen, segGen, exercise, event),
        onStatus: (status) => _handleStatus(
          sessionGen,
          exerciseGen,
          gen,
          segGen,
          exercise,
          status,
        ),
        listenFor: listenFor,
        pauseFor: pauseFor,
        useDictationMode:
            exercise.type != SpeakingExerciseType.wordPronunciation,
      );
      if (!ref.mounted ||
          sessionGen != _sessionGeneration ||
          exerciseGen != _exerciseGeneration ||
          gen != _listenGeneration) {
        // Cancel only if no newer startListening() call has taken ownership of
        // the microphone.
        if (_latestStartAttemptGen == gen) {
          unawaited(service.cancelListening());
        }
        return;
      }
      _markListeningStartedIfNeeded(sessionGen, exerciseGen, gen);
    } on SpeechRecognitionFailure catch (failure) {
      if (!ref.mounted ||
          sessionGen != _sessionGeneration ||
          exerciseGen != _exerciseGeneration ||
          gen != _listenGeneration) {
        return;
      }
      _applyFailure(failure);
    } on AppFailure catch (failure) {
      if (!ref.mounted ||
          sessionGen != _sessionGeneration ||
          exerciseGen != _exerciseGeneration ||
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
          exerciseGen != _exerciseGeneration ||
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

  void _startProcessingTimeout(
    int sessionGen,
    int exerciseGen,
    int gen, {
    Duration? duration,
  }) {
    _cancelProcessingTimer();
    _processingTimer = Timer(duration ?? _processingTimeout, () {
      if (!ref.mounted ||
          sessionGen != _sessionGeneration ||
          exerciseGen != _exerciseGeneration ||
          gen != _listenGeneration) {
        return;
      }
      if (state.phase == SpeakingSessionPhase.processing) {
        final exercise = state.currentExercise;
        if (exercise != null) {
          _finalizeWhenDoneWithoutFinal(exercise);
        }
      }
    });
  }

  /// Resolves a recognition session that ended without a non-empty
  /// `isFinal: true` result.
  ///
  /// Uses a non-empty final transcript when present, otherwise recovers the
  /// latest non-empty partial transcript from the **same** active session and
  /// marks [SpeakingSessionState.usedPartialFallback] as `true` so callers can
  /// distinguish fallback recovery from a genuine final result.
  void _finalizeWhenDoneWithoutFinal(SpeakingExercise exercise) {
    final finalTrimmed = state.finalTranscription.trim();
    if (finalTrimmed.isNotEmpty) {
      _finalizeTranscript(
        exercise,
        finalTrimmed,
        isFinalResult: true,
        usedPartialFallback: false,
        reason: RecognitionCompletionReason.finalResult,
      );
      return;
    }

    final partialTrimmed = state.partialTranscription.trim();
    if (partialTrimmed.isNotEmpty) {
      _finalizeTranscript(
        exercise,
        partialTrimmed,
        isFinalResult: false,
        usedPartialFallback: true,
        reason: RecognitionCompletionReason.partialFallback,
      );
      return;
    }

    _finalizeTranscript(
      exercise,
      '',
      isFinalResult: false,
      usedPartialFallback: false,
      reason: RecognitionCompletionReason.noSpeech,
    );
  }

  /// Stops active listening and waits in `processing` for the final result,
  /// `done` status, error, or bounded processing timeout.
  ///
  /// Does not immediately finalize from a partial transcript when Android
  /// flips `isListening` to `false` inside `stopListening()` before delivering
  /// `onResults()`.
  Future<void> stopListening() async {
    if (state.phase != SpeakingSessionPhase.listening) return;

    _userRequestedStop = true;
    final pendingRestart = _restartTimer != null;
    _cancelRestartTimer();
    _cancelTargetProgressTimer();
    final startedAt = _listenStartedAt;
    var elapsedSec = state.elapsedListeningSeconds;
    if (startedAt != null && _stoppedListeningDuration == null) {
      final elapsed = ref.read(clockProvider)().difference(startedAt);
      if (elapsed > Duration.zero) {
        _stoppedListeningDuration = elapsed;
        elapsedSec = elapsed.inSeconds;
      }
    }

    // If the user taps Stop during a brief segment-restart cooldown, finalize
    // immediately from the accumulated transcript without waiting for a timer.
    if (pendingRestart) {
      final exercise = state.currentExercise;
      if (exercise != null) {
        final combined = appendTranscriptSegment(
          _committedTranscript,
          _currentSegmentPartial,
        );
        _finalizeTranscript(
          exercise,
          combined,
          isFinalResult: _committedTranscript.isNotEmpty,
          usedPartialFallback:
              _committedTranscript.isEmpty && combined.isNotEmpty,
          reason: combined.isEmpty
              ? RecognitionCompletionReason.noSpeech
              : RecognitionCompletionReason.finalResult,
        );
      }
      return;
    }

    state = state.copyWith(
      phase: SpeakingSessionPhase.processing,
      elapsedListeningSeconds: elapsedSec,
    );
    final sessionGen = _sessionGeneration;
    final exerciseGen = _exerciseGeneration;
    final gen = _listenGeneration;
    _startProcessingTimeout(sessionGen, exerciseGen, gen);

    await ref.read(speechRecognitionServiceProvider).stopListening();
  }

  /// Cancels active listening immediately and returns to `ready`.
  Future<void> cancelListening() async {
    final sessionGen = _sessionGeneration;
    _cancelProcessingTimer();
    _resetListeningTimer();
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
        receivedFinalResult: false,
        usedPartialFallback: false,
        completionReason: RecognitionCompletionReason.none,
        clearComparison: true,
        clearFeedback: true,
        clearListeningDuration: true,
        elapsedListeningSeconds: 0,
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
    _resetListeningTimer();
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
      receivedFinalResult: false,
      usedPartialFallback: false,
      completionReason: RecognitionCompletionReason.none,
      clearComparison: true,
      clearFeedback: true,
      clearListeningDuration: true,
      elapsedListeningSeconds: 0,
      clearError: true,
      clearSaveError: true,
      clearTtsError: true,
      clearActivePlayback: true,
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
    final feedback = state.feedback;
    final targetSecs = exercise.targetDurationSeconds;
    final bool? reachedTarget =
        exercise.structuredMode == StructuredSpeakingMode.oneMinuteSpeaking &&
            targetSecs != null
        ? (feedback?.durationMs != null &&
              feedback!.durationMs! >= targetSecs * 1000)
        : null;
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
      durationMs: feedback?.durationMs,
      wordsPerMinute: feedback?.wordsPerMinute,
      wordMatchPercent: feedback?.wordMatchPercent,
      structuredMode: exercise.structuredMode,
      exerciseTitle: exercise.title,
      targetDurationSeconds: targetSecs,
      reachedTargetDuration: reachedTarget,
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
      if (attempt.completed) {
        ref.read(learningStreakProvider.notifier).notifyQualifyingActivity(now);
        final dayKey = DateKey.fromLocalDate(now);
        ref
            .read(weeklyChallengeProvider.notifier)
            .notifyEvent(
              eventType: WeeklyChallengeEventType.speakingExercise,
              eventId: 'speaking_${attempt.attemptId}',
              activityDate: now,
            );
        ref
            .read(weeklyChallengeProvider.notifier)
            .notifyEvent(
              eventType: WeeklyChallengeEventType.activeDay,
              eventId: 'active_day_$dayKey',
              activityDate: now,
            );
        ref.read(unlockedAchievementsProvider.notifier).notifyEvaluate();
      }
      final exposureOutcome = attempt.recognizedText.trim().isEmpty
          ? ExposureOutcome.served
          : (attempt.transcriptionMatched == false
                ? ExposureOutcome.incorrect
                : ExposureOutcome.correct);
      ref
          .read(vocabularyExposureProvider.notifier)
          .recordSessionCompleted(
            itemIds: [exercise.wordId ?? exercise.id],
            activityType: _exposureActivityFor(exercise.type),
            now: now,
            sessionId: state.sessionId,
            outcome: exposureOutcome,
          );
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
    _resetListeningTimer();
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
    if (state.activePlayback != null) {
      state = state.copyWith(clearActivePlayback: true);
    }
  }

  void _advanceOrComplete() {
    _cancelProcessingTimer();
    _resetListeningTimer();
    _exerciseGeneration++;
    _listenGeneration++;
    _ttsGeneration++;
    _activeStartGeneration = null;
    _pendingAttemptId = null;

    // Invalidate any lingering recognition session before exposing the next
    // exercise target (or completion summary).
    unawaited(ref.read(speechRecognitionServiceProvider).cancelListening());
    if (state.activePlayback != null) {
      unawaited(_enqueueTtsStop(ref.read(ttsServiceProvider)));
    }

    if (state.isLastExercise) {
      state = state.copyWith(
        phase: SpeakingSessionPhase.completed,
        partialTranscription: '',
        finalTranscription: '',
        receivedFinalResult: false,
        usedPartialFallback: false,
        completionReason: RecognitionCompletionReason.none,
        clearComparison: true,
        clearFeedback: true,
        clearListeningDuration: true,
        elapsedListeningSeconds: 0,
        retryCount: 0,
        clearActivePlayback: true,
        clearError: true,
        clearSaveError: true,
        clearTtsError: true,
      );
      return;
    }

    state = state.copyWith(
      phase: SpeakingSessionPhase.ready,
      currentIndex: state.currentIndex + 1,
      partialTranscription: '',
      finalTranscription: '',
      receivedFinalResult: false,
      usedPartialFallback: false,
      completionReason: RecognitionCompletionReason.none,
      clearComparison: true,
      clearFeedback: true,
      clearListeningDuration: true,
      elapsedListeningSeconds: 0,
      retryCount: 0,
      clearActivePlayback: true,
      clearError: true,
      clearSaveError: true,
      clearTtsError: true,
      currentAttemptSaved: false,
    );
  }

  bool _canAutoRestartSegment(
    SpeakingExercise exercise, {
    required bool segmentHadSpeech,
  }) {
    if (_userRequestedStop) return false;
    if (exercise.type == SpeakingExerciseType.wordPronunciation) return false;
    // Never spin silently when zero speech has been heard in non-timed modes;
    // once the user starts speaking (or in timed 1-minute mode), keep the mic
    // open safely across Android segment cutoffs.
    final isTimedOneMinute =
        exercise.structuredMode == StructuredSpeakingMode.oneMinuteSpeaking;
    final hasAnySpeech =
        segmentHadSpeech || _committedTranscript.trim().isNotEmpty;
    if (!hasAnySpeech && !isTimedOneMinute) return false;
    final maxRestarts = exercise.type == SpeakingExerciseType.sentenceSpeaking
        ? _maxSentenceRestarts
        : _maxConversationRestarts;
    if (_segmentRestartCount >= maxRestarts) return false;
    final nextEmptyCount = segmentHadSpeech ? 0 : _consecutiveEmptyRestarts + 1;
    if (nextEmptyCount >= _maxConsecutiveEmptyRestarts) return false;
    final startedAt = _listenStartedAt;
    if (startedAt != null) {
      final elapsed = ref.read(clockProvider)().difference(startedAt);
      final maxTotal = exercise.type == SpeakingExerciseType.sentenceSpeaking
          ? _maxSentenceTotalDuration
          : _maxConversationTotalDuration;
      if (elapsed >= maxTotal) return false;
    }
    return true;
  }

  void _scheduleSegmentRestart({
    required int sessionGen,
    required int exerciseGen,
    required int gen,
    required SpeakingExercise exercise,
    required String segmentText,
  }) {
    final trimmed = segmentText.trim();
    final segmentHadSpeech = trimmed.isNotEmpty;
    if (segmentHadSpeech) {
      _committedTranscript = appendTranscriptSegment(
        _committedTranscript,
        trimmed,
      );
      _consecutiveEmptyRestarts = 0;
    } else {
      _consecutiveEmptyRestarts++;
    }
    _currentSegmentPartial = '';
    _segmentRestartCount++;
    _segmentGeneration++;
    _cancelProcessingTimer();
    _cancelRestartTimer();

    state = state.copyWith(
      phase: SpeakingSessionPhase.listening,
      partialTranscription: _committedTranscript,
      clearError: true,
    );

    final scheduledSegGen = _segmentGeneration;
    _restartTimer = Timer(_segmentRestartDelay, () {
      _restartTimer = null;
      unawaited(
        _restartSegment(
          sessionGen: sessionGen,
          exerciseGen: exerciseGen,
          gen: gen,
          segGen: scheduledSegGen,
          exercise: exercise,
        ),
      );
    });
  }

  Future<void> _restartSegment({
    required int sessionGen,
    required int exerciseGen,
    required int gen,
    required int segGen,
    required SpeakingExercise exercise,
  }) async {
    if (!ref.mounted ||
        _userRequestedStop ||
        sessionGen != _sessionGeneration ||
        exerciseGen != _exerciseGeneration ||
        gen != _listenGeneration ||
        segGen != _segmentGeneration ||
        state.phase != SpeakingSessionPhase.listening) {
      return;
    }
    final service = ref.read(speechRecognitionServiceProvider);
    try {
      await service.startListening(
        onResult: (event) => _handleResult(
          sessionGen,
          exerciseGen,
          gen,
          segGen,
          exercise,
          event,
        ),
        onError: (event) =>
            _handleError(sessionGen, exerciseGen, gen, segGen, exercise, event),
        onStatus: (status) => _handleStatus(
          sessionGen,
          exerciseGen,
          gen,
          segGen,
          exercise,
          status,
        ),
        listenFor: _activeSegmentListenFor,
        pauseFor: _activeSegmentPauseFor,
        useDictationMode:
            exercise.type != SpeakingExerciseType.wordPronunciation,
      );
    } on SpeechRecognitionFailure catch (failure) {
      if (!ref.mounted ||
          sessionGen != _sessionGeneration ||
          exerciseGen != _exerciseGeneration ||
          gen != _listenGeneration ||
          segGen != _segmentGeneration) {
        return;
      }
      if (_committedTranscript.trim().isNotEmpty) {
        _finalizeTranscript(
          exercise,
          _committedTranscript,
          isFinalResult: true,
          usedPartialFallback: false,
          reason: RecognitionCompletionReason.finalResult,
        );
        return;
      }
      _applyFailure(failure);
    } catch (_) {
      if (!ref.mounted ||
          sessionGen != _sessionGeneration ||
          exerciseGen != _exerciseGeneration ||
          gen != _listenGeneration ||
          segGen != _segmentGeneration) {
        return;
      }
      if (_committedTranscript.trim().isNotEmpty) {
        _finalizeTranscript(
          exercise,
          _committedTranscript,
          isFinalResult: true,
          usedPartialFallback: false,
          reason: RecognitionCompletionReason.finalResult,
        );
        return;
      }
      state = state.copyWith(
        phase: SpeakingSessionPhase.error,
        errorMessage: 'Speech recognition stopped unexpectedly. Tap Retry.',
      );
    }
  }

  void _handleResult(
    int sessionGen,
    int exerciseGen,
    int gen,
    int segGen,
    SpeakingExercise exercise,
    SpeechRecognitionResultEvent event,
  ) {
    if (!ref.mounted ||
        sessionGen != _sessionGeneration ||
        exerciseGen != _exerciseGeneration ||
        gen != _listenGeneration ||
        segGen != _segmentGeneration ||
        !state.isBusyListening) {
      return;
    }
    final current = state.currentExercise;
    if (current == null || current.id != exercise.id) {
      return;
    }

    if (event.isFinal) {
      final finalSegment = event.recognizedWords.trim().isNotEmpty
          ? event.recognizedWords.trim()
          : _currentSegmentPartial.trim();
      final combined = appendTranscriptSegment(
        _committedTranscript,
        finalSegment,
      );

      // In conversation / structured / one-minute speaking modes, Android
      // often emits `isFinal` after a brief pause or ~15s segment cutoff.
      // Accumulate text and safely restart listening until the learner taps
      // Stop or hits the bounded session cap.
      if (current.type == SpeakingExerciseType.conversation &&
          !_userRequestedStop &&
          _canAutoRestartSegment(
            current,
            segmentHadSpeech: finalSegment.isNotEmpty,
          )) {
        _scheduleSegmentRestart(
          sessionGen: sessionGen,
          exerciseGen: exerciseGen,
          gen: gen,
          exercise: current,
          segmentText: finalSegment,
        );
        return;
      }

      if (combined.isNotEmpty) {
        _finalizeTranscript(
          current,
          combined,
          isFinalResult:
              event.recognizedWords.trim().isNotEmpty ||
              _committedTranscript.trim().isNotEmpty,
          usedPartialFallback:
              event.recognizedWords.trim().isEmpty &&
              _committedTranscript.trim().isEmpty,
          reason:
              event.recognizedWords.trim().isNotEmpty ||
                  _committedTranscript.trim().isNotEmpty
              ? RecognitionCompletionReason.finalResult
              : RecognitionCompletionReason.partialFallback,
        );
      } else {
        // Recover a valid partial transcript from the same session if Android
        // emits an empty final result.
        _finalizeWhenDoneWithoutFinal(current);
      }
      return;
    }

    // Never erase an existing non-empty live transcript with a trailing empty
    // partial update from the recognizer.
    final incoming = event.recognizedWords.trim();
    if (incoming.isNotEmpty) {
      _currentSegmentPartial = incoming;
    }
    final combinedPartial = appendTranscriptSegment(
      _committedTranscript,
      _currentSegmentPartial,
    );
    final nextPartial =
        combinedPartial.isEmpty && state.partialTranscription.trim().isNotEmpty
        ? state.partialTranscription
        : combinedPartial;

    state = state.copyWith(
      phase: state.phase == SpeakingSessionPhase.processing
          ? SpeakingSessionPhase.processing
          : SpeakingSessionPhase.listening,
      partialTranscription: nextPartial,
    );
  }

  void _handleError(
    int sessionGen,
    int exerciseGen,
    int gen,
    int segGen,
    SpeakingExercise exercise,
    SpeechRecognitionErrorEvent event,
  ) {
    if (!ref.mounted ||
        sessionGen != _sessionGeneration ||
        exerciseGen != _exerciseGeneration ||
        gen != _listenGeneration ||
        segGen != _segmentGeneration ||
        !state.isBusyListening) {
      return;
    }
    final current = state.currentExercise;
    if (current == null || current.id != exercise.id) {
      return;
    }
    _cancelProcessingTimer();

    // No-match/speech-timeout often fires mid-session on Android during a
    // thinking pause. Restart safely for sentence/conversation/structured modes
    // within the bounded retry budget; preserve any transcript already heard.
    if (event.kind == SpeechRecognitionErrorKind.noSpeech) {
      final segmentText = _currentSegmentPartial.trim();
      if (!_userRequestedStop &&
          _canAutoRestartSegment(
            current,
            segmentHadSpeech: segmentText.isNotEmpty,
          )) {
        _scheduleSegmentRestart(
          sessionGen: sessionGen,
          exerciseGen: exerciseGen,
          gen: gen,
          exercise: current,
          segmentText: segmentText,
        );
        return;
      }
      _finalizeWhenDoneWithoutFinal(current);
      return;
    }

    _cancelRestartTimer();
    _listenGeneration++;
    _segmentGeneration++;
    _activeStartGeneration = null;
    if (event.permanent) {
      unawaited(ref.read(speechRecognitionServiceProvider).cancelListening());
    }

    // Only finalize from already-committed earlier segments on a hard error;
    // never convert an uncommitted partial from a failed segment into a
    // false fallback result.
    final committed = _committedTranscript.trim();
    if (committed.isNotEmpty &&
        event.kind != SpeechRecognitionErrorKind.permissionDenied &&
        event.kind != SpeechRecognitionErrorKind.unavailable) {
      _finalizeTranscript(
        current,
        committed,
        isFinalResult: true,
        usedPartialFallback: false,
        reason: RecognitionCompletionReason.finalResult,
      );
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
    int exerciseGen,
    int gen,
    int segGen,
    SpeakingExercise exercise,
    SpeechRecognitionStatus status,
  ) {
    if (!ref.mounted ||
        sessionGen != _sessionGeneration ||
        exerciseGen != _exerciseGeneration ||
        gen != _listenGeneration ||
        segGen != _segmentGeneration ||
        !state.isBusyListening) {
      return;
    }
    final current = state.currentExercise;
    if (current == null || current.id != exercise.id) {
      return;
    }

    if (status == SpeechRecognitionStatus.listening) {
      _markListeningStartedIfNeeded(sessionGen, exerciseGen, gen);
      if (state.phase == SpeakingSessionPhase.processing) {
        _cancelProcessingTimer();
        state = state.copyWith(phase: SpeakingSessionPhase.listening);
      }
      return;
    }

    if (status == SpeechRecognitionStatus.notListening) {
      if (current.type == SpeakingExerciseType.wordPronunciation &&
          state.phase == SpeakingSessionPhase.listening) {
        state = state.copyWith(phase: SpeakingSessionPhase.processing);
        _startProcessingTimeout(sessionGen, exerciseGen, gen);
      }
      return;
    }

    if (status == SpeechRecognitionStatus.done) {
      if (!_userRequestedStop &&
          current.type == SpeakingExerciseType.conversation &&
          _canAutoRestartSegment(
            current,
            segmentHadSpeech: _currentSegmentPartial.trim().isNotEmpty,
          )) {
        _scheduleSegmentRestart(
          sessionGen: sessionGen,
          exerciseGen: exerciseGen,
          gen: gen,
          exercise: current,
          segmentText: _currentSegmentPartial,
        );
        return;
      }
      if (state.finalTranscription.trim().isNotEmpty) {
        _finalizeWhenDoneWithoutFinal(current);
        return;
      }
      if (state.partialTranscription.trim().isNotEmpty) {
        // Keep the live transcript visible in `processing` for a short bounded
        // grace window in case a genuine `isFinal: true` result arrives right
        // after `done`; otherwise recover the partial transcript.
        state = state.copyWith(phase: SpeakingSessionPhase.processing);
        _startProcessingTimeout(
          sessionGen,
          exerciseGen,
          gen,
          duration: _doneGraceWindow,
        );
        return;
      }
      _finalizeWhenDoneWithoutFinal(current);
    }
  }

  void _finalizeTranscript(
    SpeakingExercise exercise,
    String transcript, {
    required bool isFinalResult,
    required bool usedPartialFallback,
    required RecognitionCompletionReason reason,
  }) {
    final current = state.currentExercise;
    if (current == null ||
        current.id != exercise.id ||
        !state.isBusyListening) {
      return;
    }
    _cancelProcessingTimer();
    final listeningDuration = _captureElapsedListeningDuration();
    _resetListeningTimer();
    // Invalidate the completed listen session so trailing native callbacks
    // cannot overwrite this result or leak into the next exercise.
    _listenGeneration++;
    _activeStartGeneration = null;

    final trimmed = transcript.trim();
    final effectiveDuration =
        (trimmed.isEmpty &&
            listeningDuration != null &&
            listeningDuration < const Duration(milliseconds: 100))
        ? null
        : listeningDuration;
    final effectiveReason = trimmed.isEmpty
        ? RecognitionCompletionReason.noSpeech
        : reason;
    final effectiveFallback = trimmed.isEmpty ? false : usedPartialFallback;
    final comparator = ref.read(transcriptionComparatorProvider);
    final comparison = comparator.compare(
      expected: current.targetText,
      recognized: trimmed,
      type: current.type,
    );
    final evaluator = ref.read(speakingFeedbackEvaluatorProvider);
    final feedback = evaluator.evaluate(
      type: current.type,
      expectedText: current.targetText,
      recognizedText: trimmed,
      listeningDuration: effectiveDuration,
      usedPartialFallback: effectiveFallback,
    );

    state = state.copyWith(
      phase: SpeakingSessionPhase.resultAvailable,
      partialTranscription: trimmed.isEmpty ? '' : state.partialTranscription,
      finalTranscription: trimmed,
      receivedFinalResult: isFinalResult,
      usedPartialFallback: effectiveFallback,
      completionReason: effectiveReason,
      comparison: comparison,
      feedback: feedback,
      listeningDuration: effectiveDuration,
      clearListeningDuration: effectiveDuration == null,
      elapsedListeningSeconds: effectiveDuration == null
          ? 0
          : effectiveDuration.inSeconds,
      clearError: true,
    );
  }

  /// Submits a typed response for open-ended conversation or structured
  /// roleplay prompts when the learner prefers typing or speech recognition is
  /// unavailable. Never fabricates listening duration or speaking pace.
  void submitTypedResponse(String rawText) {
    final current = state.currentExercise;
    if (current == null ||
        current.type != SpeakingExerciseType.conversation ||
        state.isSaving ||
        state.isBusyListening) {
      return;
    }
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return;

    _cancelProcessingTimer();
    _resetListeningTimer();
    _listenGeneration++;
    _activeStartGeneration = null;

    final comparator = ref.read(transcriptionComparatorProvider);
    final comparison = comparator.compare(
      expected: current.targetText,
      recognized: trimmed,
      type: current.type,
    );
    final evaluator = ref.read(speakingFeedbackEvaluatorProvider);
    final feedback = evaluator.evaluate(
      type: current.type,
      expectedText: current.targetText,
      recognizedText: trimmed,
      listeningDuration: null,
      usedPartialFallback: false,
    );

    state = state.copyWith(
      phase: SpeakingSessionPhase.resultAvailable,
      partialTranscription: '',
      finalTranscription: trimmed,
      receivedFinalResult: false,
      usedPartialFallback: false,
      completionReason: RecognitionCompletionReason.finalResult,
      comparison: comparison,
      feedback: feedback,
      clearListeningDuration: true,
      elapsedListeningSeconds: 0,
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
    _resetListeningTimer();
    state = state.copyWith(
      phase: phase,
      errorMessage: failure.message,
      clearComparison: true,
      clearFeedback: true,
      clearListeningDuration: true,
      elapsedListeningSeconds: 0,
    );
  }
}
