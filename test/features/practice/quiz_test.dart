import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/app/app.dart';
import 'package:lexivora/app/theme/app_spacing.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/features/practice/application/quiz_providers.dart';
import 'package:lexivora/features/practice/data/local_quiz_attempt_repository.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/features/practice/domain/quiz_generator.dart';
import 'package:lexivora/features/practice/domain/quiz_models.dart';
import 'package:lexivora/features/vocabulary/data/local_vocabulary_seed.dart';
import 'package:lexivora/features/vocabulary/domain/vocabulary_word.dart';
import 'package:lexivora/features/vocabulary/presentation/widgets/word_card.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

class _FailingQuizPrefs extends FakePreferencesService {
  bool shouldFail = false;

  @override
  Future<void> savePracticeAttemptsJson(String json) async {
    if (shouldFail) {
      throw const StorageFailure('Unable to write quiz history.');
    }
    await super.savePracticeAttemptsJson(json);
  }
}

void main() {
  const generator = QuizGenerator();

  const smallPool = [
    VocabularyWord(
      id: 'w1',
      word: 'alpha',
      normalizedWord: 'alpha',
      partOfSpeech: 'noun',
      definition: 'First meaning.',
    ),
    VocabularyWord(
      id: 'w2',
      word: 'beta',
      normalizedWord: 'beta',
      partOfSpeech: 'noun',
      definition: 'Second meaning.',
    ),
    VocabularyWord(
      id: 'w3',
      word: 'gamma',
      normalizedWord: 'gamma',
      partOfSpeech: 'noun',
      definition: 'Third meaning.',
    ),
    VocabularyWord(
      id: 'w4',
      word: 'delta',
      normalizedWord: 'delta',
      partOfSpeech: 'noun',
      definition: 'Fourth meaning.',
    ),
  ];

  group('QuizGenerator', () {
    test('produces 4 unique options and exactly 1 correct answer', () {
      final questions = generator.generateWordToMeaningQuiz(
        words: kStarterVocabularyWords,
        seedKey: 'seed_2026_12_27',
        preferredLevel: LearningLevel.intermediate,
        maxQuestions: 10,
      );

      expect(questions.length, 10);
      for (final q in questions) {
        expect(q.options.length, 4);
        final labels = q.options.map((o) => o.label.toLowerCase()).toSet();
        expect(labels.length, 4);
        expect(q.options.where((o) => o.id == q.correctOptionId).length, 1);
        expect(q.correctOption.label, q.word.definition);
        expect(q.explanation, contains(q.word.definition));
      }
    });

    test('is deterministic for identical inputs and seedKey', () {
      final q1 = generator.generateWordToMeaningQuiz(
        words: kStarterVocabularyWords,
        seedKey: 'same_seed',
        preferredLevel: LearningLevel.advanced,
      );
      final q2 = generator.generateWordToMeaningQuiz(
        words: kStarterVocabularyWords,
        seedKey: 'same_seed',
        preferredLevel: LearningLevel.advanced,
      );

      expect(q1.map((q) => q.id).toList(), q2.map((q) => q.id).toList());
      for (var i = 0; i < q1.length; i++) {
        expect(
          q1[i].options.map((o) => o.wordId).toList(),
          q2[i].options.map((o) => o.wordId).toList(),
        );
        expect(q1[i].correctOptionId, q2[i].correctOptionId);
      }
    });

    test('skips questions when fewer than 3 distinct distractors exist', () {
      expect(
        generator.generateWordToMeaningQuiz(
          words: smallPool.take(3).toList(),
          seedKey: 'too_small',
        ),
        isEmpty,
      );

      const duplicateDefs = [
        VocabularyWord(
          id: 'd1',
          word: 'one',
          normalizedWord: 'one',
          partOfSpeech: 'noun',
          definition: 'Same definition.',
        ),
        VocabularyWord(
          id: 'd2',
          word: 'two',
          normalizedWord: 'two',
          partOfSpeech: 'noun',
          definition: 'same definition.',
        ),
        VocabularyWord(
          id: 'd3',
          word: 'three',
          normalizedWord: 'three',
          partOfSpeech: 'noun',
          definition: 'Another meaning.',
        ),
        VocabularyWord(
          id: 'd4',
          word: 'four',
          normalizedWord: 'four',
          partOfSpeech: 'noun',
          definition: 'Third meaning.',
        ),
      ];

      expect(
        generator.generateWordToMeaningQuiz(
          words: duplicateDefs,
          seedKey: 'dupes',
        ),
        isEmpty,
      );
    });

    test('deduplicates input words by ID so no question repeats', () {
      final duplicatedPool = [...smallPool, ...smallPool];
      final questions = generator.generateWordToMeaningQuiz(
        words: duplicatedPool,
        seedKey: 'dedup_ids',
        maxQuestions: 10,
      );

      expect(questions.length, 4);
      expect(questions.map((q) => q.word.id).toSet().length, 4);
    });
  });

  group('QuizAttempt validation', () {
    test(
      'rejects inconsistent score, isCorrect flag, and duplicate questions',
      () {
        final validAnswer = const QuizAnswer(
          questionId: 'q_w1',
          wordId: 'w1',
          word: 'alpha',
          selectedOptionId: 'a',
          selectedLabel: 'First meaning.',
          correctOptionId: 'a',
          correctLabel: 'First meaning.',
          isCorrect: true,
          explanation: 'alpha (noun): First meaning.',
        );

        // isCorrect disagrees with selectedOptionId vs correctOptionId.
        final mismatchedAnswer = {
          ...validAnswer.toMap(),
          'selectedOptionId': 'b',
          'isCorrect': true,
        };
        expect(QuizAnswer.tryFromMap(mismatchedAnswer), isNull);

        // score disagrees with actual correct answers count.
        expect(
          QuizAttempt.tryFromMap({
            'attemptId': 'a1',
            'quizId': 'q1',
            'completedAt': DateTime(2026, 12, 27, 10).toIso8601String(),
            'score': 0,
            'totalQuestions': 1,
            'answers': [validAnswer.toMap()],
          }),
          isNull,
        );

        // duplicate questionId inside one attempt.
        expect(
          QuizAttempt.tryFromMap({
            'attemptId': 'a2',
            'quizId': 'q1',
            'completedAt': DateTime(2026, 12, 27, 10).toIso8601String(),
            'score': 2,
            'totalQuestions': 2,
            'answers': [validAnswer.toMap(), validAnswer.toMap()],
          }),
          isNull,
        );
      },
    );

    test(
      'preserves valid sibling attempts when one record is inconsistent',
      () async {
        final prefs = FakePreferencesService();
        final validAttempt = QuizAttempt(
          attemptId: 'valid_1',
          quizId: 'q1',
          completedAt: DateTime(2026, 12, 27, 10),
          score: 1,
          totalQuestions: 1,
          answers: const [
            QuizAnswer(
              questionId: 'q_w1',
              wordId: 'w1',
              word: 'alpha',
              selectedOptionId: 'a',
              selectedLabel: 'First meaning.',
              correctOptionId: 'a',
              correctLabel: 'First meaning.',
              isCorrect: true,
              explanation: 'alpha (noun): First meaning.',
            ),
          ],
        );
        final badScoreAttempt = {
          ...validAttempt.toMap(),
          'attemptId': 'bad_score',
          'score': 0,
        };
        await prefs.savePracticeAttemptsJson(
          jsonEncode([validAttempt.toMap(), badScoreAttempt]),
        );

        final repo = LocalQuizAttemptRepository(preferencesService: prefs);
        final loaded = await repo.getAttempts();
        expect(loaded.map((a) => a.attemptId).toList(), ['valid_1']);
      },
    );
  });

  group('QuizAttempt validation', () {
    test(
      'rejects inconsistent score, isCorrect flag, and duplicate questions',
      () {
        final validAnswer = const QuizAnswer(
          questionId: 'q_w1',
          wordId: 'w1',
          word: 'alpha',
          selectedOptionId: 'a',
          selectedLabel: 'First meaning.',
          correctOptionId: 'a',
          correctLabel: 'First meaning.',
          isCorrect: true,
          explanation: 'alpha (noun): First meaning.',
        );

        // isCorrect disagrees with selectedOptionId vs correctOptionId.
        final mismatchedAnswer = {
          ...validAnswer.toMap(),
          'selectedOptionId': 'b',
          'isCorrect': true,
        };
        expect(QuizAnswer.tryFromMap(mismatchedAnswer), isNull);

        // score disagrees with actual correct answers count.
        expect(
          QuizAttempt.tryFromMap({
            'attemptId': 'a1',
            'quizId': 'q1',
            'completedAt': DateTime(2026, 12, 27, 10).toIso8601String(),
            'score': 0,
            'totalQuestions': 1,
            'answers': [validAnswer.toMap()],
          }),
          isNull,
        );

        // duplicate questionId inside one attempt.
        expect(
          QuizAttempt.tryFromMap({
            'attemptId': 'a2',
            'quizId': 'q1',
            'completedAt': DateTime(2026, 12, 27, 10).toIso8601String(),
            'score': 2,
            'totalQuestions': 2,
            'answers': [validAnswer.toMap(), validAnswer.toMap()],
          }),
          isNull,
        );
      },
    );

    test(
      'preserves valid sibling attempts when one record is inconsistent',
      () async {
        final prefs = FakePreferencesService();
        final validAttempt = QuizAttempt(
          attemptId: 'valid_1',
          quizId: 'q1',
          completedAt: DateTime(2026, 12, 27, 10),
          score: 1,
          totalQuestions: 1,
          answers: const [
            QuizAnswer(
              questionId: 'q_w1',
              wordId: 'w1',
              word: 'alpha',
              selectedOptionId: 'a',
              selectedLabel: 'First meaning.',
              correctOptionId: 'a',
              correctLabel: 'First meaning.',
              isCorrect: true,
              explanation: 'alpha (noun): First meaning.',
            ),
          ],
        );
        final badScoreAttempt = {
          ...validAttempt.toMap(),
          'attemptId': 'bad_score',
          'score': 0,
        };
        await prefs.savePracticeAttemptsJson(
          jsonEncode([validAttempt.toMap(), badScoreAttempt]),
        );

        final repo = LocalQuizAttemptRepository(preferencesService: prefs);
        final loaded = await repo.getAttempts();
        expect(loaded.map((a) => a.attemptId).toList(), ['valid_1']);
      },
    );
  });

  group('LocalQuizAttemptRepository', () {
    test('persists across instances, deduplicates attemptId, and handles corruption', () async {
      final prefs = FakePreferencesService();
      final repo1 = LocalQuizAttemptRepository(preferencesService: prefs);

      final attempt = QuizAttempt(
        attemptId: 'att_1',
        quizId: 'mcq_2026-12-27_intermediate',
        completedAt: DateTime(2026, 12, 27, 10),
        score: 1,
        totalQuestions: 1,
        answers: const [
          QuizAnswer(
            questionId: 'q_w1',
            wordId: 'w1',
            word: 'alpha',
            selectedOptionId: 'a',
            selectedLabel: 'First meaning.',
            correctOptionId: 'a',
            correctLabel: 'First meaning.',
            isCorrect: true,
            explanation: 'alpha (noun): First meaning.',
          ),
        ],
      );

      await Future.wait([
        repo1.saveAttempt(attempt),
        repo1.saveAttempt(attempt),
      ]);

      final repo2 = LocalQuizAttemptRepository(preferencesService: prefs);
      final loaded = await repo2.getAttempts();
      expect(loaded.length, 1);
      expect(loaded.first.score, 1);
      expect(loaded.first.accuracyPercent, 100);

      // Corrupt individual entry is skipped while valid entry stays.
      await prefs.savePracticeAttemptsJson(
        jsonEncode([
          attempt.toMap(),
          {'attemptId': 123},
          'bad_entry',
        ]),
      );
      final recovered = await repo2.getAttempts();
      expect(recovered.length, 1);

      // Corrupt root JSON throws StorageFailure without overwriting raw data.
      await prefs.savePracticeAttemptsJson('{broken');
      await expectLater(repo2.getAttempts(), throwsA(isA<StorageFailure>()));
      expect(prefs.getPracticeAttemptsJson(), '{broken');
    });
  });

  group('QuizSessionController', () {
    test(
      'calculates score, prevents duplicate answers, and handles save failure',
      () async {
        final prefs = _FailingQuizPrefs();
        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(prefs),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 27, 10)),
          ],
        );
        addTearDown(container.dispose);

        final controller = container.read(quizSessionProvider.notifier);
        controller.startQuiz(
          words: smallPool,
          preferredLevel: LearningLevel.intermediate,
          maxQuestions: 2,
        );

        final q1 = container.read(quizSessionProvider).currentQuestion!;
        expect(controller.submitAnswer(q1.correctOptionId), isTrue);
        // Duplicate answer on same question rejected.
        expect(controller.submitAnswer(q1.options.first.id), isFalse);

        expect(await controller.advanceOrFinish(), isTrue);

        final q2 = container.read(quizSessionProvider).currentQuestion!;
        final wrongOption = q2.options.firstWhere(
          (option) => option.id != q2.correctOptionId,
        );
        expect(controller.submitAnswer(wrongOption.id), isTrue);

        prefs.shouldFail = true;
        expect(await controller.advanceOrFinish(), isFalse);
        expect(
          container.read(quizSessionProvider).errorMessage,
          'Unable to write quiz history.',
        );
        expect(container.read(quizSessionProvider).isComplete, isTrue);

        prefs.shouldFail = false;
        expect(await controller.retryPersist(), isTrue);
        final saved = container.read(quizSessionProvider).savedAttempt!;
        expect(saved.score, 1);
        expect(saved.totalQuestions, 2);
        expect(saved.accuracyPercent, 50);
        expect(saved.incorrectAnswers.length, 1);
        // Duplicate retry is ignored once saved.
        expect(await controller.retryPersist(), isFalse);
      },
    );

    test('generates unique attemptIds across separate sessions on same fixed clock', () async {
      final prefs = FakePreferencesService();
      final fixedNow = DateTime(2026, 12, 27, 10, 0);

      final container1 = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(() => fixedNow),
        ],
      );
      addTearDown(container1.dispose);

      final c1 = container1.read(quizSessionProvider.notifier);
      c1.startQuiz(
        words: smallPool,
        preferredLevel: LearningLevel.intermediate,
        maxQuestions: 1,
      );
      final id1 = container1.read(quizSessionProvider).attemptId;
      c1.submitAnswer(
        container1.read(quizSessionProvider).currentQuestion!.correctOptionId,
      );
      expect(await c1.advanceOrFinish(), isTrue);

      // Fresh container simulates an app restart under the exact same clock.
      final container2 = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(() => fixedNow),
        ],
      );
      addTearDown(container2.dispose);

      final c2 = container2.read(quizSessionProvider.notifier);
      c2.startQuiz(
        words: smallPool,
        preferredLevel: LearningLevel.intermediate,
        maxQuestions: 1,
      );
      final id2 = container2.read(quizSessionProvider).attemptId;
      c2.submitAnswer(
        container2.read(quizSessionProvider).currentQuestion!.correctOptionId,
      );
      expect(await c2.advanceOrFinish(), isTrue);

      expect(id1, isNot(id2));
      final saved = await container2.read(quizAttemptsProvider.future);
      expect(saved.length, 2);
      expect(saved.map((a) => a.attemptId).toSet(), {id1, id2});
    });

    test('generates unique attemptIds across separate sessions on same fixed clock', () async {
      final prefs = FakePreferencesService();
      final fixedNow = DateTime(2026, 12, 27, 10, 0);

      final container1 = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(() => fixedNow),
        ],
      );
      addTearDown(container1.dispose);

      final c1 = container1.read(quizSessionProvider.notifier);
      c1.startQuiz(
        words: smallPool,
        preferredLevel: LearningLevel.intermediate,
        maxQuestions: 1,
      );
      final id1 = container1.read(quizSessionProvider).attemptId;
      c1.submitAnswer(
        container1.read(quizSessionProvider).currentQuestion!.correctOptionId,
      );
      expect(await c1.advanceOrFinish(), isTrue);

      // Fresh container simulates an app restart under the exact same clock.
      final container2 = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(() => fixedNow),
        ],
      );
      addTearDown(container2.dispose);

      final c2 = container2.read(quizSessionProvider.notifier);
      c2.startQuiz(
        words: smallPool,
        preferredLevel: LearningLevel.intermediate,
        maxQuestions: 1,
      );
      final id2 = container2.read(quizSessionProvider).attemptId;
      c2.submitAnswer(
        container2.read(quizSessionProvider).currentQuestion!.correctOptionId,
      );
      expect(await c2.advanceOrFinish(), isTrue);

      expect(id1, isNot(id2));
      final saved = await container2.read(quizAttemptsProvider.future);
      expect(saved.length, 2);
      expect(saved.map((a) => a.attemptId).toSet(), {id1, id2});
    });
  });

  group('Phase 03C Quiz UI flow', () {
    testWidgets(
      'runs complete quiz flow with feedback, score, and incorrect review',
      (tester) async {
        final prefs = FakePreferencesService(
          hasCompletedOnboarding: true,
          displayName: 'Asha',
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(prefs),
              ttsServiceProvider.overrideWithValue(FakeTtsService()),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 27, 10)),
            ],
            child: const LexivoraApp(),
          ),
        );
        await tester.pump(AppMotion.splashDelay);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Practice'));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Start quiz'),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Start quiz'));
        await tester.pumpAndSettle();

        expect(find.text('Question 1 of 10'), findsOneWidget);
        expect(find.text('Choose the best meaning.'), findsOneWidget);

        // Answer question 1 via option A.
        await tester.tap(find.text('A').first);
        await tester.pumpAndSettle();
        expect(find.text('Next question'), findsOneWidget);

        // Answer remaining questions through completion.
        for (var i = 1; i < 10; i++) {
          await tester.tap(find.text('Next question'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('A').first);
          await tester.pumpAndSettle();
        }

        await tester.tap(find.text('Finish quiz'));
        await tester.pumpAndSettle();

        expect(find.text('Quiz complete'), findsOneWidget);
        expect(find.text('Accuracy'), findsOneWidget);
        expect(
          find.text('Your result has been saved to this device.'),
          findsOneWidget,
        );

        await tester.tap(find.text('Back to Practice'));
        await tester.pumpAndSettle();
        expect(find.text('Practice'), findsWidgets);
      },
    );

    testWidgets(
      'renders Quiz screen cleanly on compact 360x640 phone at 1.3x text scale',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 640),
              textScaler: TextScaler.linear(1.3),
              disableAnimations: true,
            ),
            child: ProviderScope(
              overrides: [
                preferencesServiceProvider.overrideWithValue(
                  FakePreferencesService(
                    hasCompletedOnboarding: true,
                    displayName: 'Asha',
                  ),
                ),
                ttsServiceProvider.overrideWithValue(FakeTtsService()),
                clockProvider.overrideWithValue(
                  () => DateTime(2026, 12, 27, 10),
                ),
              ],
              child: const LexivoraApp(),
            ),
          ),
        );
        await tester.pump(AppMotion.splashDelay);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Practice'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Start quiz'),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Start quiz'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'starts full 10-question quiz even when Vocabulary search is filtered to "nuance"',
      (tester) async {
        final prefs = FakePreferencesService(
          hasCompletedOnboarding: true,
          displayName: 'Asha',
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(prefs),
              ttsServiceProvider.overrideWithValue(FakeTtsService()),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 27, 10)),
            ],
            child: const LexivoraApp(),
          ),
        );
        await tester.pump(AppMotion.splashDelay);
        await tester.pumpAndSettle();

        // Filter Vocabulary search down to fewer than 4 words (not enough for an MCQ quiz).
        await tester.tap(find.text('Vocabulary'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'nuance');
        await tester.pumpAndSettle();
        final filteredCount = find.byType(WordCard).evaluate().length;
        expect(filteredCount, greaterThan(0));
        expect(filteredCount, lessThan(4));

        // Navigate to Practice -> Start quiz; must use full published dataset.
        await tester.tap(find.text('Practice'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Start quiz'),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Start quiz'));
        await tester.pumpAndSettle();

        expect(find.text('Question 1 of 10'), findsOneWidget);
        expect(find.text('Not enough words for a quiz'), findsNothing);
      },
    );
  });
}
