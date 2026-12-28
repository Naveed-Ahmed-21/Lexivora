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

        // Stop listening resolves gracefully with partial transcript when done.
        await controller.startListening();
        speech.emitPartial('clarify');
        await controller.stopListening();
        expect(speech.stopCalls, 1);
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
  });
}
