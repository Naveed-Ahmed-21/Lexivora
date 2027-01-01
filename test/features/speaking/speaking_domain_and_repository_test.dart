import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/core/services/speech_recognition_service.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/features/practice/domain/progress_aggregator.dart';
import 'package:lexivora/features/practice/domain/quiz_models.dart';
import 'package:lexivora/features/speaking/data/conversation_prompts.dart';
import 'package:lexivora/features/speaking/data/local_speaking_repository.dart';
import 'package:lexivora/features/speaking/domain/speaking_exercise_generator.dart';
import 'package:lexivora/features/speaking/domain/speaking_models.dart';
import 'package:lexivora/features/speaking/domain/transcription_comparator.dart';
import 'package:lexivora/features/vocabulary/data/local_vocabulary_seed.dart';

import '../../fakes/fake_services.dart';

void main() {
  group('TranscriptionComparator', () {
    const comparator = TranscriptionComparator();

    test('normalizes capitalization, whitespace, quotes, and punctuation', () {
      expect(
        TranscriptionComparator.normalize('  I  enjoy,   learning\tEnglish!  '),
        'i enjoy learning english',
      );
      expect(
        TranscriptionComparator.normalize('“Don’t hesitate.”'),
        "don't hesitate",
      );
      expect(
        TranscriptionComparator.normalize("She said 'hello' to me."),
        'she said hello to me',
      );
    });

    test('returns matched when normalized words match exactly', () {
      final result = comparator.compare(
        expected: 'I enjoy learning English.',
        recognized: '  i enjoy   learning english ',
        type: SpeakingExerciseType.sentenceSpeaking,
      );

      expect(result.status, TranscriptionComparisonStatus.matched);
      expect(result.transcriptionMatched, isTrue);
      expect(result.headline, 'Transcription matched');
    });

    test('returns differs when a meaningful word changes', () {
      final result = comparator.compare(
        expected: 'I enjoy learning English.',
        recognized: 'I enjoy speaking English.',
        type: SpeakingExerciseType.sentenceSpeaking,
      );

      expect(result.status, TranscriptionComparisonStatus.differs);
      expect(result.transcriptionMatched, isFalse);
      expect(result.headline, 'Transcription differs');
    });

    test(
      'returns differs for mismatched single words (achieve vs empathy)',
      () {
        final result = comparator.compare(
          expected: 'achieve',
          recognized: 'empathy',
          type: SpeakingExerciseType.wordPronunciation,
        );

        expect(result.status, TranscriptionComparisonStatus.differs);
        expect(result.transcriptionMatched, isFalse);
        expect(result.headline, 'Transcription differs');
      },
    );

    test('matches combine vs combine and rejects combine vs combined', () {
      final matched = comparator.compare(
        expected: 'combine',
        recognized: 'combine',
        type: SpeakingExerciseType.wordPronunciation,
      );
      expect(matched.status, TranscriptionComparisonStatus.matched);
      expect(matched.transcriptionMatched, isTrue);

      final differs = comparator.compare(
        expected: 'combine',
        recognized: 'combined',
        type: SpeakingExerciseType.wordPronunciation,
      );
      expect(differs.status, TranscriptionComparisonStatus.differs);
      expect(differs.transcriptionMatched, isFalse);
    });

    test('returns empty when transcript has no words', () {
      final result = comparator.compare(
        expected: 'articulate',
        recognized: '   ...  ',
        type: SpeakingExerciseType.wordPronunciation,
      );

      expect(result.status, TranscriptionComparisonStatus.empty);
      expect(result.transcriptionMatched, isNull);
      expect(result.headline, 'Speech not recognized');
    });

    test(
      'treats conversation responses as open-ended without failing them',
      () {
        final result = comparator.compare(
          expected: 'Introduce yourself to someone new.',
          recognized: 'Hello, my name is Maya and I love reading.',
          type: SpeakingExerciseType.conversation,
        );

        expect(result.status, TranscriptionComparisonStatus.openEnded);
        expect(result.transcriptionMatched, isNull);
        expect(result.headline, 'Response transcribed');
      },
    );
  });

  group('SpeakingExerciseGenerator & conversation prompts', () {
    const generator = SpeakingExerciseGenerator();

    test(
      'builds unique curated conversation prompts across required topics',
      () {
        expect(kConversationPrompts.length, greaterThanOrEqualTo(24));
        final ids = kConversationPrompts.map((p) => p.id).toSet();
        expect(ids.length, kConversationPrompts.length);
        for (final prompt in kConversationPrompts) {
          expect(prompt.type, SpeakingExerciseType.conversation);
          expect(prompt.title.trim(), isNotEmpty);
          expect(prompt.targetText.trim(), isNotEmpty);
          expect(prompt.instruction.trim(), isNotEmpty);
          expect(prompt.sampleResponse?.trim(), isNotEmpty);
        }
      },
    );

    test(
      'reuses vocabulary library without duplicate word IDs in a session',
      () {
        for (final level in LearningLevel.values) {
          final wordItems = generator.generateWordExercises(
            words: kStarterVocabularyWords,
            preferredLevel: level,
            seedKey: 'seed_${level.name}',
            maxCount: 10,
          );
          expect(wordItems.length, 10);
          expect(wordItems.map((e) => e.wordId).toSet().length, 10);
          expect(wordItems.every((e) => e.difficulty == level), isTrue);

          final sentenceItems = generator.generateSentenceExercises(
            words: kStarterVocabularyWords,
            preferredLevel: level,
            seedKey: 'sent_${level.name}',
            maxCount: 8,
          );
          expect(sentenceItems.length, 8);
          expect(sentenceItems.map((e) => e.targetText).toSet().length, 8);
          expect(sentenceItems.every((e) => e.difficulty == level), isTrue);
        }
      },
    );
  });

  group('SpeakingAttempt serialization & LocalSpeakingRepository', () {
    SpeakingAttempt buildAttempt({
      required String id,
      String sessionId = 'session_1',
      SpeakingExerciseType type = SpeakingExerciseType.wordPronunciation,
      String expected = 'articulate',
      String recognized = 'articulate',
      bool? matched = true,
      String? wordId = 'word_001',
      DateTime? timestamp,
    }) {
      return SpeakingAttempt(
        attemptId: id,
        exerciseId: 'ex_$id',
        exerciseType: type,
        learningLevel: LearningLevel.intermediate,
        expectedText: expected,
        recognizedText: recognized,
        timestamp: timestamp ?? DateTime(2026, 12, 28, 10, 0),
        transcriptionMatched: matched,
        completed: true,
        sessionId: sessionId,
        wordId: wordId,
        retryCount: 1,
      );
    }

    test('round-trips valid SpeakingAttempt maps', () {
      final original = buildAttempt(id: 'sa_1');
      final decoded = SpeakingAttempt.tryFromMap(original.toMap());
      expect(decoded, isNotNull);
      expect(decoded!.attemptId, 'sa_1');
      expect(decoded.exerciseType, SpeakingExerciseType.wordPronunciation);
      expect(decoded.learningLevel, LearningLevel.intermediate);
      expect(decoded.transcriptionMatched, isTrue);
      expect(decoded.retryCount, 1);
      expect(decoded.wordId, 'word_001');
      expect(decoded.sessionId, 'session_1');
    });

    test('rejects invalid SpeakingAttempt maps strictly', () {
      expect(SpeakingAttempt.tryFromMap('not a map'), isNull);
      expect(SpeakingAttempt.tryFromMap({}), isNull);

      final valid = buildAttempt(id: 'sa_ok').toMap();

      // Conversation with boolean transcriptionMatched must be rejected.
      expect(
        SpeakingAttempt.tryFromMap({
          ...valid,
          'exerciseType': SpeakingExerciseType.conversation.key,
          'transcriptionMatched': true,
        }),
        isNull,
      );

      // Empty transcript with boolean transcriptionMatched must be rejected.
      expect(
        SpeakingAttempt.tryFromMap({
          ...valid,
          'recognizedText': '   ',
          'transcriptionMatched': false,
        }),
        isNull,
      );

      // Invalid retry count (NaN / negative / fractional).
      expect(
        SpeakingAttempt.tryFromMap({...valid, 'retryCount': double.nan}),
        isNull,
      );
      expect(SpeakingAttempt.tryFromMap({...valid, 'retryCount': -1}), isNull);
      expect(SpeakingAttempt.tryFromMap({...valid, 'retryCount': 1.5}), isNull);
    });

    test(
      'saves, retrieves newest-first, limits recent, and deduplicates IDs',
      () async {
        final prefs = FakePreferencesService();
        final repo = LocalSpeakingRepository(preferencesService: prefs);

        final older = buildAttempt(
          id: 'sa_older',
          timestamp: DateTime(2026, 12, 27, 9),
        );
        final newer = buildAttempt(
          id: 'sa_newer',
          timestamp: DateTime(2026, 12, 28, 12),
        );

        await repo.saveAttempt(older);
        await repo.saveAttempt(newer);
        await repo.saveAttempt(older); // duplicate no-op

        final all = await repo.getAttempts();
        expect(all.map((a) => a.attemptId).toList(), ['sa_newer', 'sa_older']);

        final recent = await repo.getRecentAttempts(limit: 1);
        expect(recent.map((a) => a.attemptId).toList(), ['sa_newer']);

        // Survives new repository instance on same storage.
        final reloaded = await LocalSpeakingRepository(
          preferencesService: prefs,
        ).getAttempts();
        expect(reloaded.length, 2);
      },
    );

    test(
      'serializes concurrent saveAttempt calls without losing writes',
      () async {
        final prefs = FakePreferencesService();
        final repo = LocalSpeakingRepository(preferencesService: prefs);

        await Future.wait([
          repo.saveAttempt(buildAttempt(id: 'sa_1')),
          repo.saveAttempt(buildAttempt(id: 'sa_2')),
          repo.saveAttempt(buildAttempt(id: 'sa_3')),
        ]);

        final all = await repo.getAttempts();
        expect(all.map((a) => a.attemptId).toSet(), {'sa_1', 'sa_2', 'sa_3'});
      },
    );

    test(
      'skips malformed sibling record while keeping valid records',
      () async {
        final prefs = FakePreferencesService();
        final valid = buildAttempt(id: 'sa_valid').toMap();
        await prefs.saveSpeakingAttemptsJson(
          jsonEncode([
            valid,
            {'attemptId': 'bad'},
            'oops',
          ]),
        );

        final repo = LocalSpeakingRepository(preferencesService: prefs);
        final all = await repo.getAttempts();
        expect(all.map((a) => a.attemptId).toList(), ['sa_valid']);
      },
    );

    test('preserves corrupted root JSON and throws StorageFailure', () async {
      final prefs = FakePreferencesService();
      const corrupt = '{not valid json';
      await prefs.saveSpeakingAttemptsJson(corrupt);

      final repo = LocalSpeakingRepository(preferencesService: prefs);
      await expectLater(repo.getAttempts(), throwsA(isA<StorageFailure>()));
      expect(prefs.getSpeakingAttemptsJson(), corrupt);
    });
  });

  group('Speaking error mapping & ProgressAggregator integration', () {
    test('maps plugin error codes to typed safe failures', () {
      expect(
        DeviceSpeechRecognitionService.mapPluginError('error_permission').kind,
        SpeechRecognitionErrorKind.permissionDenied,
      );
      expect(
        DeviceSpeechRecognitionService.mapPluginError('error_no_match').kind,
        SpeechRecognitionErrorKind.noSpeech,
      );
      expect(
        DeviceSpeechRecognitionService.mapPluginError('error_speech_timeout')
            .kind,
        SpeechRecognitionErrorKind.timeout,
      );
      expect(
        DeviceSpeechRecognitionService.mapPluginError('error_network').kind,
        SpeechRecognitionErrorKind.network,
      );
      expect(
        DeviceSpeechRecognitionService.mapPluginError(
          'error_language_unavailable',
        ).kind,
        SpeechRecognitionErrorKind.unavailable,
      );
      expect(
        DeviceSpeechRecognitionService.mapPluginError('error_busy').kind,
        SpeechRecognitionErrorKind.interrupted,
      );
    });

    test('keeps speaking stats separate from quiz accuracy in ProgressAggregator', () {
      final quizAttempt = QuizAttempt(
        attemptId: 'qa_1',
        quizId: 'mcq_2026-12-28_intermediate',
        completedAt: DateTime(2026, 12, 28, 9),
        score: 1,
        totalQuestions: 2,
        answers: const [
          QuizAnswer(
            questionId: 'q1',
            wordId: 'word_001',
            word: 'articulate',
            selectedOptionId: 'a',
            selectedLabel: 'Express clearly',
            correctOptionId: 'a',
            correctLabel: 'Express clearly',
            isCorrect: true,
            explanation: 'Correct.',
          ),
          QuizAnswer(
            questionId: 'q2',
            wordId: 'word_002',
            word: 'concise',
            selectedOptionId: 'b',
            selectedLabel: 'Long',
            correctOptionId: 'a',
            correctLabel: 'Brief',
            isCorrect: false,
            explanation: 'Brief.',
          ),
        ],
      );

      final speakingAttempts = [
        SpeakingAttempt(
          attemptId: 'sa_1',
          exerciseId: 'speak_word_word_001',
          exerciseType: SpeakingExerciseType.wordPronunciation,
          learningLevel: LearningLevel.intermediate,
          expectedText: 'articulate',
          recognizedText: 'articulate',
          timestamp: DateTime(2026, 12, 28, 10),
          transcriptionMatched: true,
          completed: true,
          sessionId: 'sess_1',
          wordId: 'word_001',
        ),
        SpeakingAttempt(
          attemptId: 'sa_2',
          exerciseId: 'speak_sentence_word_001',
          exerciseType: SpeakingExerciseType.sentenceSpeaking,
          learningLevel: LearningLevel.intermediate,
          expectedText: 'I enjoy learning English.',
          recognizedText: 'I enjoy speaking English.',
          timestamp: DateTime(2026, 12, 28, 10, 5),
          transcriptionMatched: false,
          completed: true,
          sessionId: 'sess_1',
          wordId: 'word_001',
        ),
        SpeakingAttempt(
          attemptId: 'sa_3',
          exerciseId: 'conv_001',
          exerciseType: SpeakingExerciseType.conversation,
          learningLevel: LearningLevel.beginner,
          expectedText: 'Introduce yourself.',
          recognizedText: 'Hi, I am Sam.',
          timestamp: DateTime(2026, 12, 28, 11),
          transcriptionMatched: null,
          completed: true,
          sessionId: 'sess_2',
        ),
      ];

      final snapshot = const ProgressAggregator().build(
        allWords: kStarterVocabularyWords,
        reviewRecords: const {},
        attempts: [quizAttempt],
        speakingAttempts: speakingAttempts,
        todayLearnedCount: 0,
        now: DateTime(2026, 12, 28, 12),
      );

      // Quiz accuracy stays untouched (1/2 = 50%).
      expect(snapshot.totalSessions, 1);
      expect(snapshot.overallAccuracyPercent, 50);

      // Speaking stats reflect 2 distinct sessions, 3 attempts, 1 unique word,
      // and 1/2 (50%) match rate excluding the open-ended conversation.
      expect(snapshot.speakingStats.completedSessions, 2);
      expect(snapshot.speakingStats.totalAttempts, 3);
      expect(snapshot.speakingStats.wordsPracticedCount, 1);
      expect(snapshot.speakingStats.comparedAttemptCount, 2);
      expect(snapshot.speakingStats.matchedAttemptCount, 1);
      expect(snapshot.speakingStats.transcriptionMatchPercent, 50);
    });
  });
}
