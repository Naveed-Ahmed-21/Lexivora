import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/core/services/speech_recognition_service.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/features/speaking/application/speaking_providers.dart';
import 'package:lexivora/features/speaking/application/speaking_session_controller.dart';
import 'package:lexivora/features/speaking/domain/speaking_models.dart';
import 'package:lexivora/features/speaking/domain/speaking_repository.dart';
import 'package:lexivora/features/vocabulary/data/local_vocabulary_seed.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

class _DelayedStartSpeechService extends FakeSpeechRecognitionService {
  final List<Completer<void>> startGates = [];
  Completer<void>? startGate;
  Completer<void>? nextCancelGate;

  @override
  Future<void> startListening({
    required SpeechResultCallback onResult,
    required SpeechErrorCallback onError,
    required SpeechStatusCallback onStatus,
    Duration listenFor = const Duration(seconds: 15),
    Duration pauseFor = const Duration(seconds: 3),
    String? localeId,
    bool useDictationMode = false,
  }) async {
    final gate = startGates.isNotEmpty ? startGates.removeAt(0) : startGate;
    if (gate != null) {
      await gate.future;
    }
    await super.startListening(
      onResult: onResult,
      onError: onError,
      onStatus: onStatus,
      listenFor: listenFor,
      pauseFor: pauseFor,
      localeId: localeId,
    );
  }

  @override
  Future<void> cancelListening() async {
    final gate = nextCancelGate;
    nextCancelGate = null;
    if (gate != null) {
      cancelCalls++;
      await gate.future;
      return;
    }
    await super.cancelListening();
  }
}

class _CapturingSpeakingRepository implements SpeakingRepository {
  final List<SpeakingAttempt> savedAttempts = [];
  bool failAfterSave = false;
  Completer<void>? saveGate;

  @override
  Future<List<SpeakingAttempt>> getAttempts() async =>
      List<SpeakingAttempt>.unmodifiable(savedAttempts);

  @override
  Future<List<SpeakingAttempt>> saveAttempt(SpeakingAttempt attempt) async {
    final gate = saveGate;
    if (gate != null) {
      await gate.future;
    }
    if (!savedAttempts.any((a) => a.attemptId == attempt.attemptId)) {
      savedAttempts.add(attempt);
    }
    if (failAfterSave) {
      throw const StorageFailure('Simulated post-write failure.');
    }
    return List<SpeakingAttempt>.unmodifiable(savedAttempts);
  }

  @override
  Future<List<SpeakingAttempt>> getRecentAttempts({int limit = 10}) async =>
      List<SpeakingAttempt>.unmodifiable(savedAttempts.take(limit));

  @override
  SpeakingStats computeStats(List<SpeakingAttempt> attempts) =>
      SpeakingStats.fromAttempts(attempts);
}

class _FailingSpeakingPreferencesService extends FakePreferencesService {
  bool shouldFail = false;

  @override
  Future<void> saveSpeakingAttemptsJson(String json) async {
    if (shouldFail) {
      throw const StorageFailure('Storage temporarily unavailable.');
    }
    await super.saveSpeakingAttemptsJson(json);
  }
}

class _OrderedTtsService extends FakeTtsService {
  _OrderedTtsService(this.events);

  final List<String> events;
  Completer<void>? stopGate;
  final List<Completer<void>> stopGates = [];
  final List<String> stopLabels = [];
  final List<Object?> stopErrors = [];
  Completer<void>? speakGate;

  @override
  Future<void> stop() async {
    final label = stopLabels.isNotEmpty ? stopLabels.removeAt(0) : 'tts_stop';
    final gate = stopGates.isNotEmpty ? stopGates.removeAt(0) : stopGate;
    final error = stopErrors.isNotEmpty ? stopErrors.removeAt(0) : null;
    events.add('${label}_started');
    stopCalls++;
    if (gate != null) {
      await gate.future;
    }
    if (error != null) {
      events.add('${label}_failed');
      throw error;
    }
    events.add('${label}_finished');
  }

  @override
  Future<void> speak(String text) async {
    events.add('tts_speak_started');
    spokenTexts.add(text);
    final gate = speakGate;
    if (gate != null) {
      await gate.future;
    }
    events.add('tts_speak_finished');
  }
}

class _OrderedSpeechService extends FakeSpeechRecognitionService {
  _OrderedSpeechService(this.events);

  final List<String> events;

  @override
  Future<void> startListening({
    required SpeechResultCallback onResult,
    required SpeechErrorCallback onError,
    required SpeechStatusCallback onStatus,
    Duration listenFor = const Duration(seconds: 15),
    Duration pauseFor = const Duration(seconds: 3),
    String? localeId,
    bool useDictationMode = false,
  }) async {
    events.add('mic_start');
    await super.startListening(
      onResult: onResult,
      onError: onError,
      onStatus: onStatus,
      listenFor: listenFor,
      pauseFor: pauseFor,
      localeId: localeId,
    );
  }
}

void main() {
  ProviderContainer makeContainer({
    FakePreferencesService? prefs,
    FakeSpeechRecognitionService? speech,
    FakeTtsService? tts,
  }) {
    final container = ProviderContainer(
      overrides: [
        preferencesServiceProvider.overrideWithValue(
          prefs ?? FakePreferencesService(),
        ),
        speechRecognitionServiceProvider.overrideWithValue(
          speech ?? FakeSpeechRecognitionService(),
        ),
        ttsServiceProvider.overrideWithValue(tts ?? FakeTtsService()),
        clockProvider.overrideWithValue(() => DateTime(2026, 12, 28, 10, 0)),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  group('SpeakingSessionController', () {
    test(
      'starts in initial phase and loads session exercises into ready',
      () async {
        final container = makeContainer();
        expect(
          container.read(speakingSessionProvider).phase,
          SpeakingSessionPhase.initial,
        );

        await container
            .read(speakingSessionProvider.notifier)
            .startSession(
              type: SpeakingExerciseType.wordPronunciation,
              words: kStarterVocabularyWords,
              preferredLevel: LearningLevel.beginner,
              maxCount: 2,
            );

        final state = container.read(speakingSessionProvider);
        expect(state.phase, SpeakingSessionPhase.ready);
        expect(state.totalExercises, 2);
        expect(state.currentIndex, 0);
        expect(state.currentExercise, isNotNull);
      },
    );

    test(
      'handles listening, partial results, final result, stop, and cancel',
      () async {
        final speech = FakeSpeechRecognitionService();
        final container = makeContainer(speech: speech);
        final controller = container.read(speakingSessionProvider.notifier);

        await controller.startSingleExercise(
          const SpeakingExercise(
            id: 'w_1',
            type: SpeakingExerciseType.wordPronunciation,
            difficulty: LearningLevel.beginner,
            title: 'clarify',
            targetText: 'clarify',
            instruction: 'Say the word.',
            wordId: 'word_005',
          ),
        );

        await controller.startListening();
        expect(
          container.read(speakingSessionProvider).phase,
          SpeakingSessionPhase.listening,
        );

        // Overlapping startListening call must be ignored.
        await controller.startListening();
        expect(speech.startCalls, 1);

        speech.emitPartial('clar');
        expect(
          container.read(speakingSessionProvider).partialTranscription,
          'clar',
        );

        speech.emitFinal('Clarify!');
        final resultState = container.read(speakingSessionProvider);
        expect(resultState.phase, SpeakingSessionPhase.resultAvailable);
        expect(resultState.finalTranscription, 'Clarify!');
        expect(
          resultState.comparison?.status,
          TranscriptionComparisonStatus.matched,
        );

        // Retry increments counter and returns to ready.
        await controller.retryCurrent();
        final retried = container.read(speakingSessionProvider);
        expect(retried.phase, SpeakingSessionPhase.ready);
        expect(retried.retryCount, 1);
        expect(retried.comparison, isNull);

        // Stop listening waits in processing for the final transcript rather
        // than prematurely grading a partial transcript.
        await controller.startListening();
        speech.emitPartial('clar');
        await controller.stopListening();
        expect(speech.stopCalls, 1);
        expect(
          container.read(speakingSessionProvider).phase,
          SpeakingSessionPhase.processing,
        );
        expect(
          container.read(speakingSessionProvider).finalTranscription,
          isEmpty,
        );
        speech.emitFinal('clarify');
        expect(
          container.read(speakingSessionProvider).phase,
          SpeakingSessionPhase.resultAvailable,
        );
        expect(
          container.read(speakingSessionProvider).comparison?.status,
          TranscriptionComparisonStatus.matched,
        );

        // Cancel listening returns cleanly to ready.
        await controller.retryCurrent();
        await controller.startListening();
        await controller.cancelListening();
        expect(
          container.read(speakingSessionProvider).phase,
          SpeakingSessionPhase.ready,
        );
      },
    );

    test(
      'handles permission denied, unavailable, timeout, and noSpeech',
      () async {
        final speech = FakeSpeechRecognitionService(permissionGranted: false);
        final container = makeContainer(speech: speech);
        final controller = container.read(speakingSessionProvider.notifier);

        await controller.startSingleExercise(
          const SpeakingExercise(
            id: 'w_1',
            type: SpeakingExerciseType.wordPronunciation,
            difficulty: LearningLevel.beginner,
            title: 'clarify',
            targetText: 'clarify',
            instruction: 'Say the word.',
            wordId: 'word_005',
          ),
        );

        await controller.startListening();
        expect(
          container.read(speakingSessionProvider).phase,
          SpeakingSessionPhase.permissionDenied,
        );

        // Unavailable device.
        speech.permissionGranted = true;
        speech.available = false;
        await controller.retryCurrent();
        await controller.startListening();
        expect(
          container.read(speakingSessionProvider).phase,
          SpeakingSessionPhase.recognitionUnavailable,
        );

        // Timeout error.
        speech.available = true;
        await controller.retryCurrent();
        await controller.startListening();
        speech.emitError(
          SpeechRecognitionErrorKind.timeout,
          'Listening timed out.',
        );
        expect(
          container.read(speakingSessionProvider).phase,
          SpeakingSessionPhase.error,
        );

        // No speech maps to honest empty transcript result.
        await controller.retryCurrent();
        await controller.startListening();
        speech.emitError(
          SpeechRecognitionErrorKind.noSpeech,
          'No speech recognized.',
        );
        final emptyState = container.read(speakingSessionProvider);
        expect(emptyState.phase, SpeakingSessionPhase.resultAvailable);
        expect(
          emptyState.comparison?.status,
          TranscriptionComparisonStatus.empty,
        );
      },
    );

    test(
      'reuses TtsService and stops microphone before TTS playback',
      () async {
        final speech = FakeSpeechRecognitionService();
        final tts = FakeTtsService();
        final container = makeContainer(speech: speech, tts: tts);
        final controller = container.read(speakingSessionProvider.notifier);

        await controller.startSingleExercise(
          const SpeakingExercise(
            id: 'w_1',
            type: SpeakingExerciseType.wordPronunciation,
            difficulty: LearningLevel.beginner,
            title: 'clarify',
            targetText: 'clarify',
            instruction: 'Say the word.',
            wordId: 'word_005',
          ),
        );

        await controller.startListening();
        await controller.toggleReferenceTts();
        expect(speech.cancelCalls, greaterThanOrEqualTo(1));
        expect(tts.spokenTexts, ['clarify']);
        expect(container.read(speakingSessionProvider).isTtsPlaying, isFalse);
      },
    );

    test(
      'retains transcript on repository failure and completes on retry save',
      () async {
        final prefs = _FailingSpeakingPreferencesService();
        final speech = FakeSpeechRecognitionService();
        final container = makeContainer(prefs: prefs, speech: speech);
        final controller = container.read(speakingSessionProvider.notifier);

        await controller.startSingleExercise(
          const SpeakingExercise(
            id: 's_1',
            type: SpeakingExerciseType.sentenceSpeaking,
            difficulty: LearningLevel.intermediate,
            title: 'clarify',
            targetText: 'I enjoy learning English.',
            instruction: 'Read aloud.',
            wordId: 'word_005',
          ),
        );

        await controller.startListening();
        speech.emitFinal('I enjoy learning English');

        prefs.shouldFail = true;
        final savedFirst = await controller.saveAndContinue();
        expect(savedFirst, isFalse);
        final failedState = container.read(speakingSessionProvider);
        expect(failedState.phase, SpeakingSessionPhase.resultAvailable);
        expect(failedState.saveErrorMessage, isNotNull);
        expect(failedState.finalTranscription, 'I enjoy learning English');

        prefs.shouldFail = false;
        final savedRetry = await controller.saveAndContinue();
        expect(savedRetry, isTrue);

        final doneState = container.read(speakingSessionProvider);
        expect(doneState.phase, SpeakingSessionPhase.completed);
        expect(doneState.sessionAttempts.length, 1);

        final persisted = await container.read(speakingAttemptsProvider.future);
        expect(persisted.length, 1);
        expect(persisted.first.transcriptionMatched, isTrue);
      },
    );

    test('reuses the same attemptId across retry save to prevent duplicates after post-write error', () async {
      final repo = _CapturingSpeakingRepository()..failAfterSave = true;
      final speech = FakeSpeechRecognitionService();
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(
            FakePreferencesService(),
          ),
          speakingRepositoryProvider.overrideWithValue(repo),
          speechRecognitionServiceProvider.overrideWithValue(speech),
          ttsServiceProvider.overrideWithValue(FakeTtsService()),
          clockProvider.overrideWithValue(() => DateTime(2026, 12, 28, 10, 0)),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(speakingSessionProvider.notifier);
      await controller.startSingleExercise(
        const SpeakingExercise(
          id: 'w_dup',
          type: SpeakingExerciseType.wordPronunciation,
          difficulty: LearningLevel.beginner,
          title: 'clarify',
          targetText: 'clarify',
          instruction: 'Say the word.',
          wordId: 'word_005',
        ),
      );

      await controller.startListening();
      speech.emitFinal('clarify');

      expect(await controller.saveAndContinue(), isFalse);
      expect(repo.savedAttempts.length, 1);

      repo.failAfterSave = false;
      expect(await controller.saveAndContinue(), isTrue);
      expect(repo.savedAttempts.length, 1);
    });

    test('cancels orphaned microphone start when canceled before startListening resolves', () async {
      final speech = _DelayedStartSpeechService()
        ..startGate = Completer<void>();
      final container = makeContainer(speech: speech);
      final controller = container.read(speakingSessionProvider.notifier);

      await controller.startSingleExercise(
        const SpeakingExercise(
          id: 'w_race',
          type: SpeakingExerciseType.wordPronunciation,
          difficulty: LearningLevel.beginner,
          title: 'clarify',
          targetText: 'clarify',
          instruction: 'Say the word.',
          wordId: 'word_005',
        ),
      );

      final startFuture = controller.startListening();
      await Future<void>.delayed(Duration.zero);
      final cancelsBefore = speech.cancelCalls;

      await controller.cancelListening();
      speech.startGate!.complete();
      await startFuture;

      expect(speech.cancelCalls, greaterThan(cancelsBefore));
      expect(
        container.read(speakingSessionProvider).phase,
        SpeakingSessionPhase.ready,
      );
    });

    test('newer startSingleExercise wins when racing against an older startSession', () async {
      final speech = FakeSpeechRecognitionService();
      final container = makeContainer(speech: speech);
      final controller = container.read(speakingSessionProvider.notifier);

      const newer = SpeakingExercise(
        id: 'newer_item',
        type: SpeakingExerciseType.conversation,
        difficulty: LearningLevel.advanced,
        title: 'Future goals',
        targetText: 'Talk about your goals.',
        instruction: 'Speak freely.',
      );

      await Future.wait([
        controller.startSession(
          type: SpeakingExerciseType.wordPronunciation,
          words: kStarterVocabularyWords,
          preferredLevel: LearningLevel.beginner,
        ),
        controller.startSingleExercise(newer),
      ]);

      final state = container.read(speakingSessionProvider);
      expect(state.currentExercise?.id, 'newer_item');
      expect(state.exerciseType, SpeakingExerciseType.conversation);
    });

    test('ignores stale recognition callbacks after retryCurrent', () async {
      final speech = FakeSpeechRecognitionService();
      final container = makeContainer(speech: speech);
      final controller = container.read(speakingSessionProvider.notifier);

      await controller.startSingleExercise(
        const SpeakingExercise(
          id: 'w_stale',
          type: SpeakingExerciseType.wordPronunciation,
          difficulty: LearningLevel.beginner,
          title: 'clarify',
          targetText: 'clarify',
          instruction: 'Say the word.',
          wordId: 'word_005',
        ),
      );

      await controller.startListening();
      await controller.retryCurrent();
      speech.emitFinal('stale transcript');

      final state = container.read(speakingSessionProvider);
      expect(state.phase, SpeakingSessionPhase.ready);
      expect(state.finalTranscription, isEmpty);
      expect(state.comparison, isNull);
    });

    test(
      'pending retryCurrent does not modify or stop TTS on a newer session',
      () async {
        final speech = _DelayedStartSpeechService();
        final tts = FakeTtsService();
        final container = makeContainer(speech: speech, tts: tts);
        final controller = container.read(speakingSessionProvider.notifier);

        const oldExercise = SpeakingExercise(
          id: 'old_item',
          type: SpeakingExerciseType.wordPronunciation,
          difficulty: LearningLevel.beginner,
          title: 'clarify',
          targetText: 'clarify',
          instruction: 'Say the word.',
          wordId: 'word_005',
        );
        const newExercise = SpeakingExercise(
          id: 'new_item',
          type: SpeakingExerciseType.sentenceSpeaking,
          difficulty: LearningLevel.intermediate,
          title: 'concise',
          targetText: 'Keep it concise.',
          instruction: 'Read aloud.',
          wordId: 'word_002',
        );

        await controller.startSingleExercise(oldExercise);
        final retryGate = Completer<void>();
        speech.nextCancelGate = retryGate;

        final oldRetryFuture = controller.retryCurrent();
        await Future<void>.delayed(Duration.zero);

        await controller.startSingleExercise(newExercise);
        final stopCallsAfterNewStart = tts.stopCalls;

        // Release the obsolete retryCurrent().
        retryGate.complete();
        await oldRetryFuture;

        final state = container.read(speakingSessionProvider);
        expect(state.currentExercise?.id, 'new_item');
        expect(state.retryCount, 0);
        expect(state.phase, SpeakingSessionPhase.ready);
        expect(tts.stopCalls, stopCallsAfterNewStart);
      },
    );

    test('pending cancelListening does not reset or cancel a newer listening session', () async {
      final speech = _DelayedStartSpeechService();
      final container = makeContainer(speech: speech);
      final controller = container.read(speakingSessionProvider.notifier);

      const oldExercise = SpeakingExercise(
        id: 'old_item',
        type: SpeakingExerciseType.wordPronunciation,
        difficulty: LearningLevel.beginner,
        title: 'clarify',
        targetText: 'clarify',
        instruction: 'Say the word.',
        wordId: 'word_005',
      );
      const newExercise = SpeakingExercise(
        id: 'new_item',
        type: SpeakingExerciseType.wordPronunciation,
        difficulty: LearningLevel.advanced,
        title: 'succinct',
        targetText: 'succinct',
        instruction: 'Say the word.',
        wordId: 'word_022',
      );

      await controller.startSingleExercise(oldExercise);
      await controller.startListening();

      final cancelGate = Completer<void>();
      speech.nextCancelGate = cancelGate;
      final oldCancelFuture = controller.cancelListening();
      await Future<void>.delayed(Duration.zero);

      await controller.startSingleExercise(newExercise);
      await controller.startListening();
      final cancelsWhileNewListening = speech.cancelCalls;

      // Release obsolete cancelListening().
      cancelGate.complete();
      await oldCancelFuture;

      final state = container.read(speakingSessionProvider);
      expect(state.currentExercise?.id, 'new_item');
      expect(state.phase, SpeakingSessionPhase.listening);
      expect(speech.cancelCalls, cancelsWhileNewListening);
    });

    test(
      'obsolete cleanupActiveMedia does not stop newer TTS playback',
      () async {
        final speech = _DelayedStartSpeechService();
        final speakGate = Completer<void>();
        final tts = FakeTtsService(speakFuture: speakGate.future);
        final container = makeContainer(speech: speech, tts: tts);
        final controller = container.read(speakingSessionProvider.notifier);

        await controller.startSingleExercise(
          const SpeakingExercise(
            id: 'w_tts',
            type: SpeakingExerciseType.wordPronunciation,
            difficulty: LearningLevel.beginner,
            title: 'clarify',
            targetText: 'clarify',
            instruction: 'Say the word.',
            wordId: 'word_005',
          ),
        );

        final cleanupGate = Completer<void>();
        speech.nextCancelGate = cleanupGate;
        final oldCleanupFuture = controller.cleanupActiveMedia();
        await Future<void>.delayed(Duration.zero);

        final ttsFuture = controller.toggleReferenceTts();
        await Future<void>.delayed(Duration.zero);
        final stopsBeforeOldCleanupFinishes = tts.stopCalls;
        expect(container.read(speakingSessionProvider).isTtsPlaying, isTrue);

        cleanupGate.complete();
        await oldCleanupFuture;

        expect(tts.stopCalls, stopsBeforeOldCleanupFinishes);
        expect(container.read(speakingSessionProvider).isTtsPlaying, isTrue);

        speakGate.complete();
        await ttsFuture;
        expect(container.read(speakingSessionProvider).isTtsPlaying, isFalse);
      },
    );

    test('late-resolving obsolete startListening does not cancel a newer active start', () async {
      final firstGate = Completer<void>();
      final secondGate = Completer<void>();
      final speech = _DelayedStartSpeechService()
        ..startGates.addAll([firstGate, secondGate]);
      final container = makeContainer(speech: speech);
      final controller = container.read(speakingSessionProvider.notifier);

      await controller.startSingleExercise(
        const SpeakingExercise(
          id: 'w_two_starts',
          type: SpeakingExerciseType.wordPronunciation,
          difficulty: LearningLevel.beginner,
          title: 'clarify',
          targetText: 'clarify',
          instruction: 'Say the word.',
          wordId: 'word_005',
        ),
      );

      final firstStart = controller.startListening();
      await Future<void>.delayed(Duration.zero);

      // Cancel first start, then immediately begin a second start.
      await controller.cancelListening();
      final secondStart = controller.startListening();
      await Future<void>.delayed(Duration.zero);
      final cancelsAfterSecondBegan = speech.cancelCalls;

      // First start now finishes late -> must NOT cancel second start.
      firstGate.complete();
      await firstStart;
      expect(speech.cancelCalls, cancelsAfterSecondBegan);

      // Second start completes normally and remains active.
      secondGate.complete();
      await secondStart;
      expect(
        container.read(speakingSessionProvider).phase,
        SpeakingSessionPhase.listening,
      );
      expect(speech.cancelCalls, cancelsAfterSecondBegan);
    });

    test('retryCurrent is ignored while saveAndContinue is pending and cannot corrupt completion', () async {
      final saveGate = Completer<void>();
      final repo = _CapturingSpeakingRepository()..saveGate = saveGate;
      final speech = FakeSpeechRecognitionService();
      final tts = FakeTtsService();
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(
            FakePreferencesService(),
          ),
          speakingRepositoryProvider.overrideWithValue(repo),
          speechRecognitionServiceProvider.overrideWithValue(speech),
          ttsServiceProvider.overrideWithValue(tts),
          clockProvider.overrideWithValue(() => DateTime(2026, 12, 28, 10, 0)),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(speakingSessionProvider.notifier);
      await controller.startSingleExercise(
        const SpeakingExercise(
          id: 'w_save_race',
          type: SpeakingExerciseType.wordPronunciation,
          difficulty: LearningLevel.beginner,
          title: 'clarify',
          targetText: 'clarify',
          instruction: 'Say the word.',
          wordId: 'word_005',
        ),
      );

      await controller.startListening();
      speech.emitFinal('clarify');

      final saveFuture = controller.saveAndContinue();
      expect(container.read(speakingSessionProvider).isSaving, isTrue);

      final cancelsBeforeRetry = speech.cancelCalls;
      final stopsBeforeRetry = tts.stopCalls;

      // Invoke retryCurrent() AND a duplicate saveAndContinue() mid-save.
      await controller.retryCurrent();
      expect(await controller.saveAndContinue(), isFalse);

      // Exercise must remain in saving resultAvailable state, not reset.
      final midState = container.read(speakingSessionProvider);
      expect(midState.phase, SpeakingSessionPhase.resultAvailable);
      expect(midState.isSaving, isTrue);
      expect(midState.retryCount, 0);
      expect(speech.cancelCalls, cancelsBeforeRetry);
      expect(tts.stopCalls, stopsBeforeRetry);

      saveGate.complete();
      expect(await saveFuture, isTrue);

      final doneState = container.read(speakingSessionProvider);
      expect(doneState.phase, SpeakingSessionPhase.completed);
      expect(doneState.isSaving, isFalse);
      expect(doneState.retryCount, 0);
      expect(doneState.sessionAttempts.length, 1);
      expect(repo.savedAttempts.length, 1);
    });

    test('older TTS stop finishes before newer speak starts and cannot clobber playback', () async {
      final events = <String>[];
      final stopGate = Completer<void>();
      final speakGate = Completer<void>();
      final tts = _OrderedTtsService(events);
      final container = makeContainer(tts: tts);
      final controller = container.read(speakingSessionProvider.notifier);

      await controller.startSingleExercise(
        const SpeakingExercise(
          id: 'w_tts_order',
          type: SpeakingExerciseType.wordPronunciation,
          difficulty: LearningLevel.beginner,
          title: 'clarify',
          targetText: 'clarify',
          instruction: 'Say the word.',
          wordId: 'word_005',
        ),
      );

      events.clear();
      tts.stopGate = stopGate;
      tts.speakGate = speakGate;

      final stopFuture = controller.stopReferenceTts();
      expect(events, ['tts_stop_started']);

      // Immediately request new playback while the earlier stop is pending.
      final speakFuture = controller.toggleReferenceTts();
      expect(container.read(speakingSessionProvider).isTtsPlaying, isTrue);
      // speak() must NOT have started while stop() is still running.
      expect(tts.spokenTexts, isEmpty);

      // Finish the old stop -> now speak() begins cleanly.
      stopGate.complete();
      await stopFuture;
      await Future<void>.delayed(Duration.zero);

      expect(events, [
        'tts_stop_started',
        'tts_stop_finished',
        'tts_speak_started',
      ]);
      expect(container.read(speakingSessionProvider).isTtsPlaying, isTrue);
      expect(tts.spokenTexts, ['clarify']);

      speakGate.complete();
      await speakFuture;
      expect(container.read(speakingSessionProvider).isTtsPlaying, isFalse);
      expect(events, [
        'tts_stop_started',
        'tts_stop_finished',
        'tts_speak_started',
        'tts_speak_finished',
      ]);
    });

    test('startListening waits for TTS stop to finish so mic and TTS do not overlap', () async {
      final events = <String>[];
      final stopGate = Completer<void>();
      final tts = _OrderedTtsService(events);
      final speech = _OrderedSpeechService(events);
      final container = makeContainer(speech: speech, tts: tts);
      final controller = container.read(speakingSessionProvider.notifier);

      await controller.startSingleExercise(
        const SpeakingExercise(
          id: 'w_mutex',
          type: SpeakingExerciseType.wordPronunciation,
          difficulty: LearningLevel.beginner,
          title: 'clarify',
          targetText: 'clarify',
          instruction: 'Say the word.',
          wordId: 'word_005',
        ),
      );

      events.clear();
      tts.stopGate = stopGate;

      final listenFuture = controller.startListening();
      expect(events, ['tts_stop_started']);
      expect(speech.startCalls, 0);

      stopGate.complete();
      await listenFuture;

      expect(events, ['tts_stop_started', 'tts_stop_finished', 'mic_start']);
      expect(speech.startCalls, 1);
      expect(
        container.read(speakingSessionProvider).phase,
        SpeakingSessionPhase.listening,
      );
    });

    test(
      'serializes two overlapping TTS stop operations in FIFO order',
      () async {
        final events = <String>[];
        final gateA = Completer<void>();
        final gateB = Completer<void>();
        final tts = _OrderedTtsService(events);
        final container = makeContainer(tts: tts);
        final controller = container.read(speakingSessionProvider.notifier);

        await controller.startSingleExercise(
          const SpeakingExercise(
            id: 'w_two_stops',
            type: SpeakingExerciseType.wordPronunciation,
            difficulty: LearningLevel.beginner,
            title: 'clarify',
            targetText: 'clarify',
            instruction: 'Say the word.',
            wordId: 'word_005',
          ),
        );

        events.clear();
        tts.stopCalls = 0;
        tts.stopLabels.addAll(['stop_a', 'stop_b']);
        tts.stopGates.addAll([gateA, gateB]);

        final stopAFuture = controller.stopReferenceTts();
        expect(events, ['stop_a_started']);
        expect(tts.stopCalls, 1);

        final stopBFuture = controller.stopReferenceTts();
        // Stop B must not reach the TTS service while Stop A is still pending.
        expect(events, ['stop_a_started']);
        expect(tts.stopCalls, 1);
        expect(container.read(speakingSessionProvider).isTtsPlaying, isFalse);

        gateA.complete();
        await stopAFuture;
        await Future<void>.delayed(Duration.zero);

        expect(events, ['stop_a_started', 'stop_a_finished', 'stop_b_started']);
        expect(tts.stopCalls, 2);

        gateB.complete();
        await stopBFuture;

        expect(events, [
          'stop_a_started',
          'stop_a_finished',
          'stop_b_started',
          'stop_b_finished',
        ]);
        expect(container.read(speakingSessionProvider).isTtsPlaying, isFalse);
      },
    );

    test(
      'delays playback until all overlapping TTS stop operations finish',
      () async {
        final events = <String>[];
        final gateA = Completer<void>();
        final gateB = Completer<void>();
        final speakGate = Completer<void>();
        final tts = _OrderedTtsService(events);
        final container = makeContainer(tts: tts);
        final controller = container.read(speakingSessionProvider.notifier);

        await controller.startSingleExercise(
          const SpeakingExercise(
            id: 'w_stops_then_speak',
            type: SpeakingExerciseType.wordPronunciation,
            difficulty: LearningLevel.beginner,
            title: 'clarify',
            targetText: 'clarify',
            instruction: 'Say the word.',
            wordId: 'word_005',
          ),
        );

        events.clear();
        tts.stopCalls = 0;
        tts.stopLabels.addAll(['stop_a', 'stop_b']);
        tts.stopGates.addAll([gateA, gateB]);
        tts.speakGate = speakGate;

        final stopAFuture = controller.stopReferenceTts();
        final stopBFuture = controller.stopReferenceTts();
        final speakFuture = controller.toggleReferenceTts();

        expect(container.read(speakingSessionProvider).isTtsPlaying, isTrue);
        expect(tts.spokenTexts, isEmpty);
        expect(events, ['stop_a_started']);

        gateA.complete();
        await stopAFuture;
        await Future<void>.delayed(Duration.zero);

        expect(tts.spokenTexts, isEmpty);
        expect(events, ['stop_a_started', 'stop_a_finished', 'stop_b_started']);

        gateB.complete();
        await stopBFuture;
        await Future<void>.delayed(Duration.zero);

        expect(events, [
          'stop_a_started',
          'stop_a_finished',
          'stop_b_started',
          'stop_b_finished',
          'tts_speak_started',
        ]);
        expect(tts.spokenTexts, ['clarify']);
        expect(container.read(speakingSessionProvider).isTtsPlaying, isTrue);

        speakGate.complete();
        await speakFuture;
        expect(container.read(speakingSessionProvider).isTtsPlaying, isFalse);
        expect(events, [
          'stop_a_started',
          'stop_a_finished',
          'stop_b_started',
          'stop_b_finished',
          'tts_speak_started',
          'tts_speak_finished',
        ]);
      },
    );

    test('recovers cleanly when a queued TTS stop fails without poisoning queue', () async {
      final events = <String>[];
      final gateA = Completer<void>();
      final gateB = Completer<void>();
      final tts = _OrderedTtsService(events);
      final container = makeContainer(tts: tts);
      final controller = container.read(speakingSessionProvider.notifier);

      await controller.startSingleExercise(
        const SpeakingExercise(
          id: 'w_stop_failure',
          type: SpeakingExerciseType.wordPronunciation,
          difficulty: LearningLevel.beginner,
          title: 'clarify',
          targetText: 'clarify',
          instruction: 'Say the word.',
          wordId: 'word_005',
        ),
      );

      events.clear();
      tts.stopCalls = 0;
      tts.stopLabels.addAll(['stop_a', 'stop_b']);
      tts.stopGates.addAll([gateA, gateB]);
      tts.stopErrors.addAll([
        const StorageFailure('Simulated stop failure'),
        null,
      ]);

      final stopAFuture = controller.stopReferenceTts();
      final stopBFuture = controller.stopReferenceTts();
      final speakFuture = controller.toggleReferenceTts();

      // Fail Stop A -> Stop B must still run afterward with no unhandled error.
      gateA.complete();
      await stopAFuture;
      await Future<void>.delayed(Duration.zero);

      expect(events, ['stop_a_started', 'stop_a_failed', 'stop_b_started']);
      expect(tts.spokenTexts, isEmpty);

      gateB.complete();
      await stopBFuture;
      await speakFuture;

      expect(events, [
        'stop_a_started',
        'stop_a_failed',
        'stop_b_started',
        'stop_b_finished',
        'tts_speak_started',
        'tts_speak_finished',
      ]);
      expect(tts.spokenTexts, ['clarify']);
      expect(container.read(speakingSessionProvider).isTtsPlaying, isFalse);
      expect(container.read(speakingSessionProvider).ttsErrorMessage, isNull);
    });

    test('cleanupActiveMedia racing with stop and playback cannot stop newer playback', () async {
      final events = <String>[];
      final speech = _DelayedStartSpeechService();
      final cancelGate = Completer<void>();
      final stopGate = Completer<void>();
      final speakGate = Completer<void>();
      final tts = _OrderedTtsService(events);
      final container = makeContainer(speech: speech, tts: tts);
      final controller = container.read(speakingSessionProvider.notifier);

      await controller.startSingleExercise(
        const SpeakingExercise(
          id: 'w_cleanup_race',
          type: SpeakingExerciseType.wordPronunciation,
          difficulty: LearningLevel.beginner,
          title: 'clarify',
          targetText: 'clarify',
          instruction: 'Say the word.',
          wordId: 'word_005',
        ),
      );

      // Subcase 1: cleanupActiveMedia is blocked on cancelListening while a
      // newer stop + playback sequence runs.
      events.clear();
      tts.stopCalls = 0;
      tts.stopLabels.addAll(['stop_b', 'stale_cleanup_stop']);
      tts.stopGates.addAll([stopGate]);
      tts.speakGate = speakGate;
      speech.nextCancelGate = cancelGate;

      final cleanupFuture = controller.cleanupActiveMedia();
      await Future<void>.delayed(Duration.zero);

      final stopBFuture = controller.stopReferenceTts();
      final speakFuture = controller.toggleReferenceTts();

      // Release old cleanup while Stop B is still pending.
      cancelGate.complete();
      await cleanupFuture;
      expect(tts.stopCalls, 1);
      expect(events, ['stop_b_started']);

      stopGate.complete();
      await stopBFuture;
      await Future<void>.delayed(Duration.zero);

      expect(events, [
        'stop_b_started',
        'stop_b_finished',
        'tts_speak_started',
      ]);
      expect(container.read(speakingSessionProvider).isTtsPlaying, isTrue);

      speakGate.complete();
      await speakFuture;
      expect(events, [
        'stop_b_started',
        'stop_b_finished',
        'tts_speak_started',
        'tts_speak_finished',
      ]);
      expect(container.read(speakingSessionProvider).isTtsPlaying, isFalse);

      // Subcase 2: cleanupActiveMedia has already enqueued its stop before
      // Stop B and playback are requested -> strict FIFO and no clobbering.
      events.clear();
      tts.stopCalls = 0;
      final cleanupStopGate = Completer<void>();
      final secondStopGate = Completer<void>();
      final secondSpeakGate = Completer<void>();
      tts.stopLabels
        ..clear()
        ..addAll(['cleanup_stop', 'stop_b']);
      tts.stopGates
        ..clear()
        ..addAll([cleanupStopGate, secondStopGate]);
      tts.speakGate = secondSpeakGate;

      final cleanupFuture2 = controller.cleanupActiveMedia();
      await Future<void>.delayed(Duration.zero);
      expect(events, ['cleanup_stop_started']);

      final stopBFuture2 = controller.stopReferenceTts();
      final speakFuture2 = controller.toggleReferenceTts();
      expect(events, ['cleanup_stop_started']);
      expect(container.read(speakingSessionProvider).isTtsPlaying, isTrue);

      cleanupStopGate.complete();
      await cleanupFuture2;
      await Future<void>.delayed(Duration.zero);
      // Old cleanup finished, must NOT flip isTtsPlaying to false.
      expect(container.read(speakingSessionProvider).isTtsPlaying, isTrue);
      expect(events, [
        'cleanup_stop_started',
        'cleanup_stop_finished',
        'stop_b_started',
      ]);

      secondStopGate.complete();
      await stopBFuture2;
      await Future<void>.delayed(Duration.zero);
      expect(events, [
        'cleanup_stop_started',
        'cleanup_stop_finished',
        'stop_b_started',
        'stop_b_finished',
        'tts_speak_started',
      ]);
      expect(container.read(speakingSessionProvider).isTtsPlaying, isTrue);

      secondSpeakGate.complete();
      await speakFuture2;
      expect(events, [
        'cleanup_stop_started',
        'cleanup_stop_finished',
        'stop_b_started',
        'stop_b_finished',
        'tts_speak_started',
        'tts_speak_finished',
      ]);
      expect(container.read(speakingSessionProvider).isTtsPlaying, isFalse);
    });

    test('ignores late callbacks from previous exercise after advancing (empathy -> achieve)', () async {
      final speech = _CallbackRetainingSpeechService();
      final container = makeContainer(speech: speech);
      final controller = container.read(speakingSessionProvider.notifier);

      await controller.startSession(
        type: SpeakingExerciseType.wordPronunciation,
        words: kStarterVocabularyWords,
        preferredLevel: LearningLevel.beginner,
        maxCount: 2,
      );

      final firstTarget = container
          .read(speakingSessionProvider)
          .currentExercise!
          .targetText;
      final secondTarget = container
          .read(speakingSessionProvider)
          .exercises[1]
          .targetText;

      await controller.startListening();
      final oldOnResult = speech.capturedOnResult!;
      final oldOnStatus = speech.capturedOnStatus!;

      // Complete exercise 1 with its own target word.
      oldOnResult(
        SpeechRecognitionResultEvent(
          recognizedWords: firstTarget,
          isFinal: true,
        ),
      );
      expect(
        container.read(speakingSessionProvider).comparison?.status,
        TranscriptionComparisonStatus.matched,
      );

      // Save and advance to exercise 2.
      final saved = await controller.saveAndContinue();
      expect(saved, isTrue);

      final afterAdvance = container.read(speakingSessionProvider);
      expect(afterAdvance.phase, SpeakingSessionPhase.ready);
      expect(afterAdvance.currentExercise?.targetText, secondTarget);
      expect(afterAdvance.partialTranscription, isEmpty);
      expect(afterAdvance.finalTranscription, isEmpty);
      expect(afterAdvance.comparison, isNull);
      expect(afterAdvance.retryCount, 0);

      // Simulate Android Looper delivering late partial/final/done callbacks
      // from exercise 1 AFTER exercise 2 is active.
      oldOnResult(
        SpeechRecognitionResultEvent(
          recognizedWords: firstTarget,
          isFinal: false,
        ),
      );
      oldOnResult(
        SpeechRecognitionResultEvent(
          recognizedWords: firstTarget,
          isFinal: true,
        ),
      );
      oldOnStatus(SpeechRecognitionStatus.done);

      final afterLateCallbacks = container.read(speakingSessionProvider);
      expect(afterLateCallbacks.phase, SpeakingSessionPhase.ready);
      expect(afterLateCallbacks.currentExercise?.targetText, secondTarget);
      expect(afterLateCallbacks.partialTranscription, isEmpty);
      expect(afterLateCallbacks.finalTranscription, isEmpty);
      expect(afterLateCallbacks.comparison, isNull);
    });

    test('trailing duplicate final callback cannot overwrite finalized result or falsely match', () async {
      final speech = _CallbackRetainingSpeechService();
      final container = makeContainer(speech: speech);
      final controller = container.read(speakingSessionProvider.notifier);

      await controller.startSingleExercise(
        const SpeakingExercise(
          id: 'w_achieve',
          type: SpeakingExerciseType.wordPronunciation,
          difficulty: LearningLevel.beginner,
          title: 'achieve',
          targetText: 'achieve',
          instruction: 'Say the word.',
          wordId: 'word_001',
        ),
      );

      await controller.startListening();
      final onResult = speech.capturedOnResult!;

      // First final result differs -> must show Transcription differs.
      onResult(
        const SpeechRecognitionResultEvent(
          recognizedWords: 'empathy',
          isFinal: true,
        ),
      );
      final firstResult = container.read(speakingSessionProvider);
      expect(
        firstResult.comparison?.status,
        TranscriptionComparisonStatus.differs,
      );
      expect(firstResult.comparison?.headline, 'Transcription differs');

      // Late duplicate final result must be ignored completely.
      onResult(
        const SpeechRecognitionResultEvent(
          recognizedWords: 'achieve',
          isFinal: true,
        ),
      );
      final afterDuplicate = container.read(speakingSessionProvider);
      expect(afterDuplicate.finalTranscription, 'empathy');
      expect(
        afterDuplicate.comparison?.status,
        TranscriptionComparisonStatus.differs,
      );
    });

    test(
      'disposing provider invalidates outstanding recognition callbacks',
      () async {
        final speech = _CallbackRetainingSpeechService();
        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(
              FakePreferencesService(),
            ),
            speechRecognitionServiceProvider.overrideWithValue(speech),
            ttsServiceProvider.overrideWithValue(FakeTtsService()),
            clockProvider.overrideWithValue(
              () => DateTime(2026, 12, 28, 10, 0),
            ),
          ],
        );

        final controller = container.read(speakingSessionProvider.notifier);
        await controller.startSingleExercise(
          const SpeakingExercise(
            id: 'w_dispose',
            type: SpeakingExerciseType.wordPronunciation,
            difficulty: LearningLevel.beginner,
            title: 'achieve',
            targetText: 'achieve',
            instruction: 'Say the word.',
            wordId: 'word_001',
          ),
        );

        await controller.startListening();
        final onResult = speech.capturedOnResult!;
        final onStatus = speech.capturedOnStatus!;

        container.dispose();

        // Must not throw or mutate disposed notifier state.
        onResult(
          const SpeechRecognitionResultEvent(
            recognizedWords: 'achieve',
            isFinal: true,
          ),
        );
        onStatus(SpeechRecognitionStatus.done);
      },
    );

    test('configures extended listenFor and pauseFor specifically for Word Pronunciation', () async {
      final speech = _CallbackRetainingSpeechService();
      final container = makeContainer(speech: speech);
      final controller = container.read(speakingSessionProvider.notifier);

      await controller.startSingleExercise(
        const SpeakingExercise(
          id: 'w_durations',
          type: SpeakingExerciseType.wordPronunciation,
          difficulty: LearningLevel.beginner,
          title: 'fortuitous',
          targetText: 'fortuitous',
          instruction: 'Say the word.',
          wordId: 'word_200',
        ),
      );
      await controller.startListening();
      expect(speech.capturedListenFor, const Duration(seconds: 25));
      expect(speech.capturedPauseFor, const Duration(seconds: 5));

      await controller.cancelListening();

      await controller.startSingleExercise(
        const SpeakingExercise(
          id: 's_durations',
          type: SpeakingExerciseType.sentenceSpeaking,
          difficulty: LearningLevel.intermediate,
          title: 'concise',
          targetText: 'Keep it concise.',
          instruction: 'Read aloud.',
          wordId: 'word_002',
        ),
      );
      await controller.startListening();
      expect(speech.capturedListenFor, const Duration(seconds: 45));
      expect(speech.capturedPauseFor, const Duration(seconds: 5));
    });

    test('transitions to processing on notListening and accepts delayed final transcript', () async {
      final speech = _CallbackRetainingSpeechService();
      final container = makeContainer(speech: speech);
      final controller = container.read(speakingSessionProvider.notifier);

      await controller.startSingleExercise(
        const SpeakingExercise(
          id: 'w_pause_then_final',
          type: SpeakingExerciseType.wordPronunciation,
          difficulty: LearningLevel.beginner,
          title: 'achieve',
          targetText: 'achieve',
          instruction: 'Say the word.',
          wordId: 'word_001',
        ),
      );

      await controller.startListening();
      speech.emitPartial('ach');
      // Android emits notListening after onEndOfSpeech before onResults.
      speech.capturedOnStatus!(SpeechRecognitionStatus.notListening);

      final midState = container.read(speakingSessionProvider);
      expect(midState.phase, SpeakingSessionPhase.processing);
      expect(midState.partialTranscription, 'ach');
      expect(midState.finalTranscription, isEmpty);
      expect(midState.comparison, isNull);

      // Delayed final transcript arrives and is accepted cleanly.
      speech.capturedOnResult!(
        const SpeechRecognitionResultEvent(
          recognizedWords: 'achieve',
          isFinal: true,
        ),
      );
      final finalState = container.read(speakingSessionProvider);
      expect(finalState.phase, SpeakingSessionPhase.resultAvailable);
      expect(finalState.finalTranscription, 'achieve');
      expect(
        finalState.comparison?.status,
        TranscriptionComparisonStatus.matched,
      );

      // Subsequent done callback cannot clear or alter the valid final result.
      speech.capturedOnStatus!(SpeechRecognitionStatus.done);
      final afterDone = container.read(speakingSessionProvider);
      expect(afterDone.finalTranscription, 'achieve');
      expect(
        afterDone.comparison?.status,
        TranscriptionComparisonStatus.matched,
      );
    });

    testWidgets(
      'recovers partial transcript "combine" after explicit stop when no final callback arrives',
      (tester) async {
        final speech = _CallbackRetainingSpeechService();
        final container = makeContainer(speech: speech);
        final controller = container.read(speakingSessionProvider.notifier);

        await controller.startSingleExercise(
          const SpeakingExercise(
            id: 'w_combine_stop',
            type: SpeakingExerciseType.wordPronunciation,
            difficulty: LearningLevel.beginner,
            title: 'combine',
            targetText: 'combine',
            instruction: 'Say the word.',
            wordId: 'word_combine',
          ),
        );

        await controller.startListening();
        speech.emitPartial('combine');
        await controller.stopListening();

        final processingState = container.read(speakingSessionProvider);
        expect(processingState.phase, SpeakingSessionPhase.processing);
        expect(processingState.partialTranscription, 'combine');
        expect(processingState.finalTranscription, isEmpty);

        // Advance past the bounded processing timeout with no final callback.
        await tester.pump(const Duration(seconds: 5));

        final recovered = container.read(speakingSessionProvider);
        expect(recovered.phase, SpeakingSessionPhase.resultAvailable);
        expect(recovered.finalTranscription, 'combine');
        expect(recovered.receivedFinalResult, isFalse);
        expect(recovered.usedPartialFallback, isTrue);
        expect(
          recovered.completionReason,
          RecognitionCompletionReason.partialFallback,
        );
        expect(
          recovered.comparison?.status,
          TranscriptionComparisonStatus.matched,
        );
        expect(recovered.comparison?.headline, 'Transcription matched');

        // Retry must clear previous partial and fallback metadata completely.
        await controller.retryCurrent();
        final retried = container.read(speakingSessionProvider);
        expect(retried.phase, SpeakingSessionPhase.ready);
        expect(retried.partialTranscription, isEmpty);
        expect(retried.finalTranscription, isEmpty);
        expect(retried.receivedFinalResult, isFalse);
        expect(retried.usedPartialFallback, isFalse);
        expect(retried.completionReason, RecognitionCompletionReason.none);
        expect(retried.comparison, isNull);
      },
    );

    testWidgets(
      'prefers genuine final transcript over partial transcript for "combine" and "combines"',
      (tester) async {
        final speech = _CallbackRetainingSpeechService();
        final container = makeContainer(speech: speech);
        final controller = container.read(speakingSessionProvider.notifier);

        await controller.startSingleExercise(
          const SpeakingExercise(
            id: 'w_combine_final',
            type: SpeakingExerciseType.wordPronunciation,
            difficulty: LearningLevel.beginner,
            title: 'combine',
            targetText: 'combine',
            instruction: 'Say the word.',
            wordId: 'word_combine',
          ),
        );

        // Partial "combine" followed by final "combine" -> genuine final match.
        await controller.startListening();
        speech.emitPartial('combine');
        speech.capturedOnStatus!(SpeechRecognitionStatus.done);
        expect(
          container.read(speakingSessionProvider).phase,
          SpeakingSessionPhase.processing,
        );
        speech.capturedOnResult!(
          const SpeechRecognitionResultEvent(
            recognizedWords: 'combine',
            isFinal: true,
          ),
        );
        final matched = container.read(speakingSessionProvider);
        expect(matched.phase, SpeakingSessionPhase.resultAvailable);
        expect(matched.finalTranscription, 'combine');
        expect(matched.receivedFinalResult, isTrue);
        expect(matched.usedPartialFallback, isFalse);
        expect(
          matched.completionReason,
          RecognitionCompletionReason.finalResult,
        );
        expect(
          matched.comparison?.status,
          TranscriptionComparisonStatus.matched,
        );

        // Partial "combine" followed by final "combines" -> final wins (differs).
        await controller.retryCurrent();
        await controller.startListening();
        speech.emitPartial('combine');
        speech.capturedOnResult!(
          const SpeechRecognitionResultEvent(
            recognizedWords: 'combines',
            isFinal: true,
          ),
        );
        final differs = container.read(speakingSessionProvider);
        expect(differs.finalTranscription, 'combines');
        expect(differs.receivedFinalResult, isTrue);
        expect(differs.usedPartialFallback, isFalse);
        expect(
          differs.comparison?.status,
          TranscriptionComparisonStatus.differs,
        );
      },
    );

    testWidgets(
      'waits briefly on done and recovers partial transcript if no final result arrives',
      (tester) async {
        final speech = _CallbackRetainingSpeechService();
        final container = makeContainer(speech: speech);
        final controller = container.read(speakingSessionProvider.notifier);

        await controller.startSingleExercise(
          const SpeakingExercise(
            id: 'w_no_final',
            type: SpeakingExerciseType.wordPronunciation,
            difficulty: LearningLevel.beginner,
            title: 'gregarious',
            targetText: 'gregarious',
            instruction: 'Say the word.',
            wordId: 'word_210',
          ),
        );

        await controller.startListening();
        speech.emitPartial('greg');
        speech.capturedOnStatus!(SpeechRecognitionStatus.done);

        // Still processing during the short grace window for late final results.
        expect(
          container.read(speakingSessionProvider).phase,
          SpeakingSessionPhase.processing,
        );
        expect(
          container.read(speakingSessionProvider).partialTranscription,
          'greg',
        );

        // After grace window expires, recovers "greg" as partial fallback.
        await tester.pump(const Duration(milliseconds: 600));

        final resultState = container.read(speakingSessionProvider);
        expect(resultState.phase, SpeakingSessionPhase.resultAvailable);
        expect(resultState.finalTranscription, 'greg');
        expect(resultState.receivedFinalResult, isFalse);
        expect(resultState.usedPartialFallback, isTrue);
        expect(
          resultState.completionReason,
          RecognitionCompletionReason.partialFallback,
        );
        expect(
          resultState.comparison?.status,
          TranscriptionComparisonStatus.differs,
        );
      },
    );

    test('does not convert genuine recognition error into partial fallback recovery', () async {
      final speech = _CallbackRetainingSpeechService();
      final container = makeContainer(speech: speech);
      final controller = container.read(speakingSessionProvider.notifier);

      await controller.startSingleExercise(
        const SpeakingExercise(
          id: 'w_combine_err',
          type: SpeakingExerciseType.wordPronunciation,
          difficulty: LearningLevel.beginner,
          title: 'combine',
          targetText: 'combine',
          instruction: 'Say the word.',
          wordId: 'word_combine',
        ),
      );

      await controller.startListening();
      speech.emitPartial('combine');
      speech.emitError(
        SpeechRecognitionErrorKind.network,
        'Speech recognition requires a network connection.',
      );

      final errorState = container.read(speakingSessionProvider);
      expect(errorState.phase, SpeakingSessionPhase.error);
      expect(errorState.usedPartialFallback, isFalse);
      expect(errorState.comparison, isNull);
      expect(
        errorState.errorMessage,
        'Speech recognition requires a network connection.',
      );
    });

    test('recovers partial transcript on noSpeech or empty final result, shows noSpeech when both empty', () async {
      final speech = _CallbackRetainingSpeechService();
      final container = makeContainer(speech: speech);
      final controller = container.read(speakingSessionProvider.notifier);

      await controller.startSingleExercise(
        const SpeakingExercise(
          id: 'w_combine_empty',
          type: SpeakingExerciseType.wordPronunciation,
          difficulty: LearningLevel.beginner,
          title: 'combine',
          targetText: 'combine',
          instruction: 'Say the word.',
          wordId: 'word_combine',
        ),
      );

      // Empty final after valid partial "combine" recovers "combine".
      await controller.startListening();
      speech.emitPartial('combine');
      speech.capturedOnResult!(
        const SpeechRecognitionResultEvent(recognizedWords: '', isFinal: true),
      );
      final recoveredFromEmptyFinal = container.read(speakingSessionProvider);
      expect(recoveredFromEmptyFinal.finalTranscription, 'combine');
      expect(recoveredFromEmptyFinal.usedPartialFallback, isTrue);
      expect(recoveredFromEmptyFinal.receivedFinalResult, isFalse);

      // Trailing empty partial must not erase valid partial "combine".
      await controller.retryCurrent();
      await controller.startListening();
      speech.emitPartial('combine');
      speech.emitPartial('   ');
      expect(
        container.read(speakingSessionProvider).partialTranscription,
        'combine',
      );
      speech.emitError(SpeechRecognitionErrorKind.noSpeech, 'No speech.');
      final recoveredFromNoSpeech = container.read(speakingSessionProvider);
      expect(recoveredFromNoSpeech.finalTranscription, 'combine');
      expect(recoveredFromNoSpeech.usedPartialFallback, isTrue);

      // Neither partial nor final -> honest Speech not recognized.
      await controller.retryCurrent();
      await controller.startListening();
      speech.capturedOnStatus!(SpeechRecognitionStatus.done);
      final emptyState = container.read(speakingSessionProvider);
      expect(emptyState.phase, SpeakingSessionPhase.resultAvailable);
      expect(emptyState.finalTranscription, isEmpty);
      expect(emptyState.usedPartialFallback, isFalse);
      expect(emptyState.completionReason, RecognitionCompletionReason.noSpeech);
      expect(
        emptyState.comparison?.status,
        TranscriptionComparisonStatus.empty,
      );
      expect(emptyState.comparison?.headline, 'Speech not recognized');
    });

    test(
      'returns to listening if recognizer restarts after notListening',
      () async {
        final speech = _CallbackRetainingSpeechService();
        final container = makeContainer(speech: speech);
        final controller = container.read(speakingSessionProvider.notifier);

        await controller.startSingleExercise(
          const SpeakingExercise(
            id: 'w_restart',
            type: SpeakingExerciseType.wordPronunciation,
            difficulty: LearningLevel.beginner,
            title: 'admonish',
            targetText: 'admonish',
            instruction: 'Say the word.',
            wordId: 'word_220',
          ),
        );

        await controller.startListening();
        speech.capturedOnStatus!(SpeechRecognitionStatus.notListening);
        expect(
          container.read(speakingSessionProvider).phase,
          SpeakingSessionPhase.processing,
        );

        speech.capturedOnStatus!(SpeechRecognitionStatus.listening);
        expect(
          container.read(speakingSessionProvider).phase,
          SpeakingSessionPhase.listening,
        );
      },
    );
  });
}

class _CallbackRetainingSpeechService extends FakeSpeechRecognitionService {
  SpeechResultCallback? capturedOnResult;
  SpeechErrorCallback? capturedOnError;
  SpeechStatusCallback? capturedOnStatus;
  Duration? capturedListenFor;
  Duration? capturedPauseFor;

  @override
  Future<void> startListening({
    required SpeechResultCallback onResult,
    required SpeechErrorCallback onError,
    required SpeechStatusCallback onStatus,
    Duration listenFor = const Duration(seconds: 15),
    Duration pauseFor = const Duration(seconds: 3),
    String? localeId,
    bool useDictationMode = false,
  }) async {
    capturedOnResult = onResult;
    capturedOnError = onError;
    capturedOnStatus = onStatus;
    capturedListenFor = listenFor;
    capturedPauseFor = pauseFor;
    await super.startListening(
      onResult: onResult,
      onError: onError,
      onStatus: onStatus,
      listenFor: listenFor,
      pauseFor: pauseFor,
      localeId: localeId,
    );
  }
}
