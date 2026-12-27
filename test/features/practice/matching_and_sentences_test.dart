import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/app/app.dart';
import 'package:lexivora/app/theme/app_spacing.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/features/practice/application/matching_providers.dart';
import 'package:lexivora/features/practice/application/quiz_providers.dart';
import 'package:lexivora/features/practice/application/sentence_completion_providers.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/features/practice/domain/matching_generator.dart';
import 'package:lexivora/features/practice/domain/sentence_completion_generator.dart';
import 'package:lexivora/features/vocabulary/data/local_vocabulary_seed.dart';
import 'package:lexivora/features/vocabulary/domain/vocabulary_word.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

class _FailingAttemptsPrefs extends FakePreferencesService {
  bool shouldFail = false;

  @override
  Future<void> savePracticeAttemptsJson(String json) async {
    if (shouldFail) {
      throw const StorageFailure('Storage write failed.');
    }
    await super.savePracticeAttemptsJson(json);
  }
}

void main() {
  const matchingGenerator = MatchingGenerator();
  const sentenceGenerator = SentenceCompletionGenerator();

  const samplePool = [
    VocabularyWord(
      id: 'w1',
      word: 'clarify',
      normalizedWord: 'clarify',
      partOfSpeech: 'verb',
      definition: 'To make an idea easier to understand.',
      examples: ['Please clarify the final step!'],
    ),
    VocabularyWord(
      id: 'w2',
      word: 'resilient',
      normalizedWord: 'resilient',
      partOfSpeech: 'adjective',
      definition: 'Able to recover quickly from setbacks.',
      examples: ['Resilient learners keep steady habits.'],
    ),
    VocabularyWord(
      id: 'w3',
      word: 'verify',
      normalizedWord: 'verify',
      partOfSpeech: 'verb',
      definition: 'To check that something is accurate.',
      examples: ['Always verify your facts before sharing.'],
    ),
    VocabularyWord(
      id: 'w4',
      word: 'concise',
      normalizedWord: 'concise',
      partOfSpeech: 'adjective',
      definition: 'Clear and brief with few words.',
      examples: ['Write a concise summary, please.'],
    ),
  ];

  group('MatchingGenerator', () {
    test(
      'generates deterministic unique pairs without identical alignment',
      () {
        final round1 = matchingGenerator.generateRound(
          words: kStarterVocabularyWords,
          seedKey: 'match_seed_1',
          preferredLevel: LearningLevel.intermediate,
          pairCount: 5,
        );
        final round2 = matchingGenerator.generateRound(
          words: kStarterVocabularyWords,
          seedKey: 'match_seed_1',
          preferredLevel: LearningLevel.intermediate,
          pairCount: 5,
        );

        expect(round1.pairCount, 5);
        expect(
          round1.items.map((e) => e.definition.toLowerCase()).toSet().length,
          5,
        );
        expect(
          round1.shuffledWords.map((e) => e.wordId).toList(),
          round2.shuffledWords.map((e) => e.wordId).toList(),
        );
        expect(
          round1.shuffledMeanings.map((e) => e.wordId).toList(),
          round2.shuffledMeanings.map((e) => e.wordId).toList(),
        );
        expect(
          round1.shuffledWords.map((e) => e.wordId).toList(),
          isNot(round1.shuffledMeanings.map((e) => e.wordId).toList()),
        );
      },
    );

    test(
      'deduplicates ambiguous inputs and returns empty if fewer than 2 pairs',
      () {
        const duplicateDefs = [
          VocabularyWord(
            id: 'a',
            word: 'one',
            normalizedWord: 'one',
            partOfSpeech: 'noun',
            definition: 'Same meaning.',
          ),
          VocabularyWord(
            id: 'b',
            word: 'two',
            normalizedWord: 'two',
            partOfSpeech: 'noun',
            definition: 'same meaning.',
          ),
        ];

        expect(
          matchingGenerator
              .generateRound(words: duplicateDefs, seedKey: 'dup_seed')
              .isEmpty,
          isTrue,
        );
        expect(
          matchingGenerator
              .generateRound(words: [samplePool.first], seedKey: 'single')
              .isEmpty,
          isTrue,
        );
      },
    );
  });

  group('SentenceCompletionGenerator', () {
    test(
      'masks single case-insensitive whole word and preserves punctuation',
      () {
        expect(
          SentenceCompletionGenerator.maskTargetWord(
            sentence: 'Please clarify the final step!',
            targetWord: 'clarify',
          ),
          'Please _____ the final step!',
        );
        expect(
          SentenceCompletionGenerator.maskTargetWord(
            sentence: 'Resilient learners keep steady habits.',
            targetWord: 'resilient',
          ),
          '_____ learners keep steady habits.',
        );
        expect(
          SentenceCompletionGenerator.maskTargetWord(
            sentence: 'Write a concise summary, please.',
            targetWord: 'CONCISE',
          ),
          'Write a _____ summary, please.',
        );
      },
    );

    test('skips missing, partial, and ambiguous multiple-match sentences', () {
      // Zero occurrences
      expect(
        SentenceCompletionGenerator.maskTargetWord(
          sentence: 'This sentence omits the target.',
          targetWord: 'clarify',
        ),
        isNull,
      );
      // Multiple occurrences (ambiguous)
      expect(
        SentenceCompletionGenerator.maskTargetWord(
          sentence: 'Verify once, then verify again.',
          targetWord: 'verify',
        ),
        isNull,
      );
      // Partial substring only (must not mask inside another word)
      expect(
        SentenceCompletionGenerator.maskTargetWord(
          sentence: 'She can articulate her ideas clearly.',
          targetWord: 'art',
        ),
        isNull,
      );
      // Hyphenated compounds must not be split
      expect(
        SentenceCompletionGenerator.maskTargetWord(
          sentence: 'Use a self-clarify check before sending.',
          targetWord: 'clarify',
        ),
        isNull,
      );
      expect(
        SentenceCompletionGenerator.maskTargetWord(
          sentence: 'Try a clarify-first approach.',
          targetWord: 'clarify',
        ),
        isNull,
      );
      // Possessives/contractions with apostrophes must not be masked
      expect(
        SentenceCompletionGenerator.maskTargetWord(
          sentence: "Clarify's tone matters here.",
          targetWord: 'clarify',
        ),
        isNull,
      );
      // Leading/trailing punctuation and standalone single quotes are preserved
      expect(
        SentenceCompletionGenerator.maskTargetWord(
          sentence: '“Articulate,” she replied.',
          targetWord: 'articulate',
        ),
        '“_____,” she replied.',
      );
      expect(
        SentenceCompletionGenerator.maskTargetWord(
          sentence: "He said 'clarify' clearly.",
          targetWord: 'clarify',
        ),
        "He said '_____' clearly.",
      );
      // Full hyphenated target word matches cleanly as one unit
      expect(
        SentenceCompletionGenerator.maskTargetWord(
          sentence: 'Give forward-thinking advice.',
          targetWord: 'forward-thinking',
        ),
        'Give _____ advice.',
      );
    });

    test(
      'generates verified 4-option questions and skips unmatchable words',
      () {
        final questions = sentenceGenerator.generateQuestions(
          words: kStarterVocabularyWords,
          seedKey: 'sc_seed',
          preferredLevel: LearningLevel.intermediate,
          maxQuestions: 8,
        );

        expect(questions, isNotEmpty);
        for (final q in questions) {
          expect(q.maskedSentence, contains('_____'));
          expect(q.options.length, 4);
          expect(q.options.map((o) => o.label.toLowerCase()).toSet().length, 4);
          expect(q.options.where((o) => o.id == q.correctOptionId).length, 1);
          expect(q.correctOption.label, q.word.word);
        }

        // Pool with zero valid examples yields empty list (never fabricates).
        const noExamples = [
          VocabularyWord(
            id: 'n1',
            word: 'one',
            normalizedWord: 'one',
            partOfSpeech: 'noun',
            definition: 'Meaning one.',
          ),
          VocabularyWord(
            id: 'n2',
            word: 'two',
            normalizedWord: 'two',
            partOfSpeech: 'noun',
            definition: 'Meaning two.',
          ),
          VocabularyWord(
            id: 'n3',
            word: 'three',
            normalizedWord: 'three',
            partOfSpeech: 'noun',
            definition: 'Meaning three.',
          ),
          VocabularyWord(
            id: 'n4',
            word: 'four',
            normalizedWord: 'four',
            partOfSpeech: 'noun',
            definition: 'Meaning four.',
          ),
        ];
        expect(
          sentenceGenerator.generateQuestions(
            words: noExamples,
            seedKey: 'no_ex',
          ),
          isEmpty,
        );
      },
    );
  });

  group('MatchingSessionController & persistence', () {
    test(
      'tracks first-try score, blocks matched selections, and persists',
      () async {
        final prefs = _FailingAttemptsPrefs();
        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(prefs),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 27, 10)),
          ],
        );
        addTearDown(container.dispose);

        final controller = container.read(matchingSessionProvider.notifier);
        controller.startRound(
          words: samplePool,
          preferredLevel: LearningLevel.intermediate,
          pairCount: 2,
        );

        final items = container.read(matchingSessionProvider).round.items;
        final first = items[0];
        final second = items[1];

        // Incorrect pair twice preserves first-try miss while counting misses.
        await controller.selectWord(first.wordId);
        await controller.selectMeaning(second.wordId);
        await controller.selectWord(first.wordId);
        await controller.selectMeaning(second.wordId);
        expect(container.read(matchingSessionProvider).incorrectAttempts, 2);
        expect(
          container.read(matchingSessionProvider).lastFeedbackCorrect,
          isFalse,
        );

        // Correct match for first word.
        await controller.selectWord(first.wordId);
        await controller.selectMeaning(first.wordId);
        expect(container.read(matchingSessionProvider).matchedCount, 1);

        // Selecting already-matched word is ignored.
        await controller.selectWord(first.wordId);
        expect(container.read(matchingSessionProvider).selectedWordId, isNull);

        // Final match with simulated storage failure -> retry succeeds once.
        prefs.shouldFail = true;
        await controller.selectWord(second.wordId);
        await controller.selectMeaning(second.wordId);
        expect(container.read(matchingSessionProvider).isComplete, isTrue);
        expect(
          container.read(matchingSessionProvider).errorMessage,
          'Storage write failed.',
        );

        prefs.shouldFail = false;
        expect(await controller.retryPersist(), isTrue);
        expect(await controller.retryPersist(), isFalse); // duplicate ignored

        final saved = await container.read(quizAttemptsProvider.future);
        expect(saved.length, 1);
        expect(saved.first.score, 1); // 1 of 2 matched on first try
        expect(saved.first.totalQuestions, 2);
        expect(saved.first.incorrectAnswers.length, 1);
        expect(saved.first.quizId, startsWith('match_'));
      },
    );
  });

  group('SentenceCompletionController & persistence', () {
    test('prevents duplicate answers and persists completed attempt', () async {
      final prefs = FakePreferencesService();
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(() => DateTime(2026, 12, 27, 10)),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(
        sentenceCompletionSessionProvider.notifier,
      );
      controller.startSession(
        words: samplePool,
        preferredLevel: LearningLevel.intermediate,
        maxQuestions: 2,
      );

      final q1 = container
          .read(sentenceCompletionSessionProvider)
          .currentQuestion!;
      expect(controller.submitAnswer(q1.correctOptionId), isTrue);
      expect(controller.submitAnswer(q1.options.first.id), isFalse);
      expect(await controller.advanceOrFinish(), isTrue);

      final q2 = container
          .read(sentenceCompletionSessionProvider)
          .currentQuestion!;
      expect(controller.submitAnswer(q2.correctOptionId), isTrue);
      expect(await controller.advanceOrFinish(), isTrue);

      // Restart simulation with fresh container.
      final container2 = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(() => DateTime(2026, 12, 27, 10)),
        ],
      );
      addTearDown(container2.dispose);
      final attempts = await container2.read(quizAttemptsProvider.future);
      expect(attempts.length, 1);
      expect(attempts.first.score, 2);
      expect(attempts.first.quizId, startsWith('sentence_'));
    });
  });

  group('Phase 03D UI flows & responsive layout', () {
    testWidgets(
      'navigates to Matching and Sentence completion from Practice cleanly on 360x640 at 1.3x',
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
          find.text('Start matching'),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Start matching'));
        await tester.pumpAndSettle();
        expect(find.text('0 of 5 matched'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byTooltip('Close matching'));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Start sentences'),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Start sentences'));
        await tester.pumpAndSettle();
        expect(find.text('Sentence 1 of 8'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Answer sentence 1 and verify unmasked feedback appears.
        await tester.ensureVisible(find.text('A').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('A').first);
        await tester.pumpAndSettle();
        expect(find.text('Next sentence'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
