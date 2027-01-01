import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/app/theme/app_theme.dart';
import 'package:lexivora/core/services/secure_key_store.dart';
import 'package:lexivora/core/services/speech_recognition_service.dart';
import 'package:lexivora/features/ai_backend/application/ai_backend_providers.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/features/speaking/application/speaking_providers.dart';
import 'package:lexivora/features/speaking/application/speaking_session_controller.dart';
import 'package:lexivora/features/speaking/data/local_speaking_repository.dart';
import 'package:lexivora/features/speaking/domain/speaking_feedback.dart';
import 'package:lexivora/features/speaking/domain/speaking_models.dart';
import 'package:lexivora/features/speaking/domain/transcription_comparator.dart';
import 'package:lexivora/features/speaking/presentation/widgets/speaking_result_view.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

const _sentenceExercise = SpeakingExercise(
  id: 'sent_test_1',
  type: SpeakingExerciseType.sentenceSpeaking,
  difficulty: LearningLevel.intermediate,
  title: 'Sentence speaking',
  targetText: 'She can articulate complex project goals clearly.',
  instruction: 'Read the sentence aloud.',
  wordId: 'word_001',
);

const _conversationExercise = SpeakingExercise(
  id: 'conv_test_1',
  type: SpeakingExerciseType.conversation,
  difficulty: LearningLevel.intermediate,
  title: 'Meeting update',
  targetText: 'Describe what your team finished this week.',
  instruction: 'Answer in your own words.',
  sampleResponse: 'We finished the testing checklist and fixed two bugs.',
);

void main() {
  group('TranscriptComparison sequence alignment', () {
    test(
      'handles exact, case-insensitive, and punctuation-normalized matches',
      () {
        final result = TranscriptComparison.align(
          expected: 'Don’t forget, we need clear goals!',
          recognized: "don't forget we need clear goals",
        );

        expect(result.wordMatchPercent, 100);
        expect(result.correctCount, 6);
        expect(result.missingCount, 0);
        expect(result.substitutedCount, 0);
        expect(result.extraCount, 0);
        expect(result.hasDifferences, isFalse);
        expect(result.originalExpected, 'Don’t forget, we need clear goals!');
        expect(result.originalRecognized, "don't forget we need clear goals");
      },
    );

    test(
      'identifies missing, substituted, and extra words deterministically',
      () {
        final missing = TranscriptComparison.align(
          expected: 'Please review the updated draft today',
          recognized: 'Please review updated today',
        );
        expect(missing.correctCount, 4);
        expect(missing.missingCount, 2);
        expect(missing.missingWords, ['the', 'draft']);
        expect(missing.wordMatchPercent, 67);

        final substituted = TranscriptComparison.align(
          expected: 'Speak clearly and slowly',
          recognized: 'Speak closely and slowly',
        );
        expect(substituted.correctCount, 3);
        expect(substituted.substitutedCount, 1);
        expect(substituted.substitutedExpectedWords, ['clearly']);
        expect(
          substituted.wordFeedback
              .firstWhere((w) => w.kind == WordAlignmentKind.substituted)
              .recognizedWord,
          'closely',
        );

        final extra = TranscriptComparison.align(
          expected: 'Thank you very much',
          recognized: 'uh thank you very very much',
        );
        expect(extra.correctCount, 4);
        expect(extra.extraCount, 2);
        expect(extra.wordMatchPercent, 100);
      },
    );

    test('handles repeated words without set-based collapsing', () {
      final result = TranscriptComparison.align(
        expected: 'very very good day',
        recognized: 'very good day',
      );

      expect(result.expectedWordCount, 4);
      expect(result.recognizedWordCount, 3);
      expect(result.correctCount, 3);
      expect(result.missingCount, 1);
      expect(result.wordMatchPercent, 75);
    });

    test(
      'handles empty expected, empty recognized, partial, and Unicode text',
      () {
        final emptyRec = TranscriptComparison.align(
          expected: 'Hello world',
          recognized: '   ',
        );
        expect(emptyRec.missingCount, 2);
        expect(emptyRec.wordMatchPercent, 0);

        final emptyExp = TranscriptComparison.align(
          expected: '',
          recognized: 'hello world',
        );
        expect(emptyExp.extraCount, 2);
        expect(emptyExp.wordMatchPercent, isNull);

        final bothEmpty = TranscriptComparison.align(
          expected: '...',
          recognized: '   ',
        );
        expect(bothEmpty.wordFeedback, isEmpty);
        expect(bothEmpty.wordMatchPercent, isNull);

        final unicode = TranscriptComparison.align(
          expected: 'Meet at the café — naïve approach!',
          recognized: 'meet at the café naïve approach',
        );
        expect(unicode.wordMatchPercent, 100);
        expect(unicode.hasDifferences, isFalse);

        final partial = TranscriptComparison.align(
          expected: 'We should schedule a quick follow up meeting',
          recognized: 'We should schedule',
        );
        expect(partial.correctCount, 3);
        expect(partial.missingCount, 5);
        expect(partial.wordMatchPercent, 38);
      },
    );
  });

  group('SpeakingPace calculation', () {
    test(
      'calculates WPM accurately for valid sentence/conversation durations',
      () {
        final pace = SpeakingPace.calculate(
          duration: const Duration(seconds: 6),
          recognizedWordCount: 12,
          exerciseType: SpeakingExerciseType.sentenceSpeaking,
        );
        expect(pace, isNotNull);
        expect(pace!.wordsPerMinute, 120);
        expect(pace.formattedDuration, '6.0s');

        final longPace = SpeakingPace.calculate(
          duration: const Duration(seconds: 72),
          recognizedWordCount: 144,
          exerciseType: SpeakingExerciseType.conversation,
        );
        expect(longPace!.formattedDuration, '1m 12s');
        expect(longPace.wordsPerMinute, 120);
      },
    );

    test('excludes zero, negative, null, very short durations, empty text, and single words', () {
      expect(
        SpeakingPace.calculate(
          duration: null,
          recognizedWordCount: 10,
          exerciseType: SpeakingExerciseType.sentenceSpeaking,
        ),
        isNull,
      );
      expect(
        SpeakingPace.calculate(
          duration: Duration.zero,
          recognizedWordCount: 10,
          exerciseType: SpeakingExerciseType.sentenceSpeaking,
        ),
        isNull,
      );
      expect(
        SpeakingPace.calculate(
          duration: const Duration(seconds: -2),
          recognizedWordCount: 10,
          exerciseType: SpeakingExerciseType.sentenceSpeaking,
        ),
        isNull,
      );

      final tooShort = SpeakingPace.calculate(
        duration: const Duration(milliseconds: 500),
        recognizedWordCount: 3,
        exerciseType: SpeakingExerciseType.sentenceSpeaking,
      );
      expect(tooShort, isNotNull);
      expect(tooShort!.wordsPerMinute, isNull);

      final emptyWords = SpeakingPace.calculate(
        duration: const Duration(seconds: 4),
        recognizedWordCount: 0,
        exerciseType: SpeakingExerciseType.conversation,
      );
      expect(emptyWords, isNotNull);
      expect(emptyWords!.wordsPerMinute, isNull);

      final singleWord = SpeakingPace.calculate(
        duration: const Duration(seconds: 2),
        recognizedWordCount: 1,
        exerciseType: SpeakingExerciseType.wordPronunciation,
      );
      expect(singleWord, isNotNull);
      expect(singleWord!.wordsPerMinute, isNull);
    });
  });

  group('SpeakingFeedbackEvaluator', () {
    const evaluator = SpeakingFeedbackEvaluator();

    test('classifies high, moderate, low, no speech, and open-ended feedback honestly', () {
      final high = evaluator.evaluate(
        type: SpeakingExerciseType.sentenceSpeaking,
        expectedText: 'She can articulate complex goals clearly',
        recognizedText: 'She can articulate complex goals clearly',
        listeningDuration: const Duration(seconds: 3),
      );
      expect(high.status, SpeakingFeedbackStatus.highMatch);
      expect(high.shouldSuggestRetry, isFalse);
      expect(high.wordMatchPercent, 100);
      expect(high.wordsPerMinute, 120);
      expect(high.limitationNote, contains('not phoneme accuracy'));

      final moderate = evaluator.evaluate(
        type: SpeakingExerciseType.sentenceSpeaking,
        expectedText: 'Please review the updated draft today',
        recognizedText: 'Please review updated today',
      );
      expect(moderate.status, SpeakingFeedbackStatus.moderateMatch);
      expect(moderate.shouldSuggestRetry, isTrue);
      expect(moderate.suggestions.join(' '), contains('the'));

      final low = evaluator.evaluate(
        type: SpeakingExerciseType.sentenceSpeaking,
        expectedText: 'We discussed our quarterly roadmap together',
        recognizedText: 'hello there',
      );
      expect(low.status, SpeakingFeedbackStatus.lowMatch);
      expect(low.shouldSuggestRetry, isTrue);
      expect(low.wordMatchPercent, 0);

      final noSpeech = evaluator.evaluate(
        type: SpeakingExerciseType.sentenceSpeaking,
        expectedText: 'Speak clearly',
        recognizedText: '',
      );
      expect(noSpeech.status, SpeakingFeedbackStatus.noSpeech);
      expect(noSpeech.speechRecognized, isFalse);
      expect(noSpeech.sufficientForComparison, isFalse);
      expect(noSpeech.wordMatchPercent, isNull);

      final conversation = evaluator.evaluate(
        type: SpeakingExerciseType.conversation,
        expectedText: 'Describe your day.',
        recognizedText: 'I worked on my project and met my team.',
        listeningDuration: const Duration(seconds: 4),
      );
      expect(conversation.status, SpeakingFeedbackStatus.openEnded);
      expect(conversation.comparison, isNull);
      expect(conversation.wordMatchPercent, isNull);
      expect(conversation.wordsPerMinute, 135);
    });
  });

  group('SpeakingAttempt persistence compatibility', () {
    test('loads legacy records without feedback fields and persists new feedback fields', () async {
      final prefs = FakePreferencesService();
      final legacy = {
        'attemptId': 'legacy_1',
        'exerciseId': 'ex_legacy',
        'exerciseType': 'sentence_speaking',
        'learningLevel': 'intermediate',
        'expectedText': 'Legacy target sentence.',
        'recognizedText': 'Legacy target sentence.',
        'timestamp': DateTime(2026, 12, 20, 10, 0).toIso8601String(),
        'transcriptionMatched': true,
        'completed': true,
        'sessionId': 'sess_legacy',
        'wordId': 'word_001',
        'retryCount': 0,
      };
      // Include malformed feedback records which must be skipped safely.
      final malformedDuration = {
        ...legacy,
        'attemptId': 'bad_dur',
        'durationMs': -100,
      };
      final malformedPercent = {
        ...legacy,
        'attemptId': 'bad_pct',
        'wordMatchPercent': 140,
      };
      final malformedConversationMatch = {
        ...legacy,
        'attemptId': 'bad_conv',
        'exerciseType': 'conversation',
        'transcriptionMatched': null,
        'wordMatchPercent': 80,
      };
      await prefs.saveSpeakingAttemptsJson(
        jsonEncode([
          legacy,
          malformedDuration,
          malformedPercent,
          malformedConversationMatch,
        ]),
      );

      final repo1 = LocalSpeakingRepository(preferencesService: prefs);
      final loaded = await repo1.getAttempts();
      expect(loaded.length, 1);
      expect(loaded.first.attemptId, 'legacy_1');
      expect(loaded.first.durationMs, isNull);
      expect(loaded.first.wordsPerMinute, isNull);
      expect(loaded.first.wordMatchPercent, isNull);

      final enriched = SpeakingAttempt(
        attemptId: 'new_1',
        exerciseId: 'sent_test_1',
        exerciseType: SpeakingExerciseType.sentenceSpeaking,
        learningLevel: LearningLevel.intermediate,
        expectedText: 'She can articulate complex goals.',
        recognizedText: 'She can articulate goals.',
        timestamp: DateTime(2026, 12, 31, 11, 0),
        transcriptionMatched: false,
        completed: true,
        sessionId: 'sess_new',
        wordId: 'word_001',
        retryCount: 1,
        durationMs: 4000,
        wordsPerMinute: 60,
        wordMatchPercent: 80,
      );
      await repo1.saveAttempt(enriched);

      // Restart with a fresh repository instance over the same storage.
      final repo2 = LocalSpeakingRepository(preferencesService: prefs);
      final afterRestart = await repo2.getAttempts();
      expect(afterRestart.length, 2);
      final savedNew = afterRestart.firstWhere((a) => a.attemptId == 'new_1');
      expect(savedNew.durationMs, 4000);
      expect(savedNew.wordsPerMinute, 60);
      expect(savedNew.wordMatchPercent, 80);
    });
  });

  group('SpeakingSessionController duration & retry lifecycle', () {
    test('measures active duration, resets transcript/duration on retry, and avoids duplicates', () async {
      var clock = DateTime(2026, 12, 31, 10, 0, 0);
      final prefs = FakePreferencesService();
      final speech = FakeSpeechRecognitionService();
      final tts = FakeTtsService();
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(() => clock),
          speechRecognitionServiceProvider.overrideWithValue(speech),
          ttsServiceProvider.overrideWithValue(tts),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(speakingSessionProvider.notifier);
      await controller.startSingleExercise(_sentenceExercise);

      // Attempt 1: 4 seconds active listening.
      await controller.startListening();
      clock = clock.add(const Duration(seconds: 4));
      speech.emitFinal('She can articulate complex project goals clearly');

      var state = container.read(speakingSessionProvider);
      expect(state.phase, SpeakingSessionPhase.resultAvailable);
      expect(state.listeningDuration, const Duration(seconds: 4));
      expect(state.feedback?.wordMatchPercent, 100);
      expect(state.feedback?.wordsPerMinute, 105);

      // Retry must cancel recognition and clear previous transcript & duration.
      await controller.retryCurrent();
      state = container.read(speakingSessionProvider);
      expect(state.phase, SpeakingSessionPhase.ready);
      expect(state.finalTranscription, isEmpty);
      expect(state.listeningDuration, isNull);
      expect(state.feedback, isNull);
      expect(state.retryCount, 1);
      expect(speech.cancelCalls, greaterThan(0));

      // Attempt 2: 7 seconds active listening, then save & verify single record.
      await controller.startListening();
      clock = clock.add(const Duration(seconds: 7));
      speech.emitFinal('She can articulate project goals clearly');

      state = container.read(speakingSessionProvider);
      expect(state.listeningDuration, const Duration(seconds: 7));
      expect(state.feedback?.comparison?.missingWords, ['complex']);
      expect(state.feedback?.wordMatchPercent, 86);

      final saved = await controller.saveAndContinue();
      expect(saved, isTrue);

      final attempts = await container.read(speakingAttemptsProvider.future);
      expect(attempts.length, 1);
      expect(attempts.first.durationMs, 7000);
      expect(attempts.first.wordMatchPercent, 86);
      expect(attempts.first.retryCount, 1);
    });

    test(
      'omits misleading 0.0s listening duration on instant empty recognition',
      () async {
        var clock = DateTime(2026, 12, 31, 15, 0, 0);
        final speech = FakeSpeechRecognitionService();
        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(
              FakePreferencesService(),
            ),
            clockProvider.overrideWithValue(() => clock),
            speechRecognitionServiceProvider.overrideWithValue(speech),
            ttsServiceProvider.overrideWithValue(FakeTtsService()),
          ],
        );
        addTearDown(container.dispose);

        final controller = container.read(speakingSessionProvider.notifier);
        await controller.startSingleExercise(
          const SpeakingExercise(
            id: 'word_empty_1',
            type: SpeakingExerciseType.wordPronunciation,
            difficulty: LearningLevel.beginner,
            title: 'achieve',
            targetText: 'achieve',
            instruction: 'Say the word aloud.',
            wordId: 'word_005',
          ),
        );

        await controller.startListening();
        clock = clock.add(const Duration(milliseconds: 25));
        speech.emitStatus(SpeechRecognitionStatus.done);

        final state = container.read(speakingSessionProvider);
        expect(state.phase, SpeakingSessionPhase.resultAvailable);
        expect(state.completionReason, RecognitionCompletionReason.noSpeech);
        expect(state.listeningDuration, isNull);
        expect(state.feedback?.pace, isNull);
      },
    );

    test(
      'omits misleading 0.0s listening duration on instant empty recognition',
      () async {
        var clock = DateTime(2026, 12, 31, 15, 0, 0);
        final speech = FakeSpeechRecognitionService();
        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(
              FakePreferencesService(),
            ),
            clockProvider.overrideWithValue(() => clock),
            speechRecognitionServiceProvider.overrideWithValue(speech),
            ttsServiceProvider.overrideWithValue(FakeTtsService()),
          ],
        );
        addTearDown(container.dispose);

        final controller = container.read(speakingSessionProvider.notifier);
        await controller.startSingleExercise(
          const SpeakingExercise(
            id: 'word_empty_1',
            type: SpeakingExerciseType.wordPronunciation,
            difficulty: LearningLevel.beginner,
            title: 'achieve',
            targetText: 'achieve',
            instruction: 'Say the word aloud.',
            wordId: 'word_005',
          ),
        );

        await controller.startListening();
        clock = clock.add(const Duration(milliseconds: 25));
        speech.emitStatus(SpeechRecognitionStatus.done);

        final state = container.read(speakingSessionProvider);
        expect(state.phase, SpeakingSessionPhase.resultAvailable);
        expect(state.completionReason, RecognitionCompletionReason.noSpeech);
        expect(state.listeningDuration, isNull);
        expect(state.feedback?.pace, isNull);
      },
    );
  });

  group('SpeakingResultView widgets', () {
    Widget wrap(Widget child) {
      return ProviderScope(
        overrides: [
          preferencesServiceProvider.overrideWithValue(
            FakePreferencesService(),
          ),
          secureKeyStoreProvider.overrideWithValue(InMemorySecureKeyStore()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      );
    }

    testWidgets(
      'shows word-level alignment, pace, and suggestions cleanly at 360x640 with 1.3x text scale',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        const evaluator = SpeakingFeedbackEvaluator();
        const comparator = TranscriptionComparator();
        const recognized = 'She can articulated project goals extra clearly';
        final comparison = comparator.compare(
          expected: _sentenceExercise.targetText,
          recognized: recognized,
          type: _sentenceExercise.type,
        );
        final feedback = evaluator.evaluate(
          type: _sentenceExercise.type,
          expectedText: _sentenceExercise.targetText,
          recognizedText: recognized,
          listeningDuration: const Duration(milliseconds: 4200),
        );
        var retried = false;

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
            child: wrap(
              SpeakingResultView(
                state: SpeakingSessionState(
                  phase: SpeakingSessionPhase.resultAvailable,
                  exerciseType: _sentenceExercise.type,
                  exercises: const [_sentenceExercise],
                  finalTranscription: recognized,
                  comparison: comparison,
                  feedback: feedback,
                  listeningDuration: const Duration(milliseconds: 4200),
                ),
                exercise: _sentenceExercise,
                comparison: comparison,
                onRetry: () => retried = true,
                onContinue: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Recognized-word coverage'), findsOneWidget);
        expect(find.text('Word-by-word comparison'), findsOneWidget);
        expect(find.text('Listening time'), findsOneWidget);
        expect(find.text('4.2s'), findsOneWidget);
        expect(find.text('Pace (approx.)'), findsOneWidget);
        expect(find.text('Suggestions'), findsOneWidget);
        expect(find.textContaining('not phoneme accuracy'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(find.text('Retry speaking'));
        await tester.tap(find.text('Retry speaking'));
        expect(retried, isTrue);
      },
    );

    testWidgets(
      'shows open-ended conversation result without word-level exact matching',
      (tester) async {
        const evaluator = SpeakingFeedbackEvaluator();
        const comparator = TranscriptionComparator();
        const recognized = 'We completed the release checklist today';
        final comparison = comparator.compare(
          expected: _conversationExercise.targetText,
          recognized: recognized,
          type: _conversationExercise.type,
        );
        final feedback = evaluator.evaluate(
          type: _conversationExercise.type,
          expectedText: _conversationExercise.targetText,
          recognizedText: recognized,
          listeningDuration: const Duration(seconds: 3),
        );

        await tester.pumpWidget(
          wrap(
            SpeakingResultView(
              state: SpeakingSessionState(
                phase: SpeakingSessionPhase.resultAvailable,
                exerciseType: _conversationExercise.type,
                exercises: const [_conversationExercise],
                finalTranscription: recognized,
                comparison: comparison,
                feedback: feedback,
                listeningDuration: const Duration(seconds: 3),
              ),
              exercise: _conversationExercise,
              comparison: comparison,
              onRetry: () {},
              onContinue: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Response transcribed'), findsOneWidget);
        expect(find.text('Recognized-word coverage'), findsNothing);
        expect(find.text('Word-by-word comparison'), findsNothing);
        expect(find.text('120 WPM'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
