import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/app/theme/app_colors.dart';
import 'package:lexivora/app/theme/app_theme.dart';
import 'package:lexivora/features/practice/application/matching_providers.dart';
import 'package:lexivora/features/practice/application/quiz_providers.dart';
import 'package:lexivora/features/practice/application/sentence_completion_providers.dart';
import 'package:lexivora/features/practice/application/vocabulary_exposure_providers.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/features/practice/domain/vocabulary_exposure.dart';
import 'package:lexivora/features/practice/presentation/practice_home_screen.dart';
import 'package:lexivora/features/speaking/application/speaking_providers.dart';
import 'package:lexivora/features/speaking/domain/speaking_models.dart';
import 'package:lexivora/features/speaking/domain/structured_speaking_mode.dart';
import 'package:lexivora/features/speaking/presentation/speaking_home_screen.dart';
import 'package:lexivora/features/vocabulary/data/local_vocabulary_seed.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

void main() {
  final fixedNow = DateTime(2026, 12, 31, 18, 0);

  group('Full-app audit regression tests', () {
    test('Quiz, Matching, and Sentence Completion rotate on consecutive same-day starts', () {
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(
            FakePreferencesService(),
          ),
          clockProvider.overrideWithValue(() => fixedNow),
        ],
      );
      addTearDown(container.dispose);

      // MCQ Quiz
      final quizCtrl = container.read(quizSessionProvider.notifier);
      quizCtrl.startQuiz(
        words: kStarterVocabularyWords,
        preferredLevel: LearningLevel.beginner,
        maxQuestions: 5,
      );
      final q1 = container
          .read(quizSessionProvider)
          .questions
          .map((q) => q.word.id)
          .toSet();
      quizCtrl.startQuiz(
        words: kStarterVocabularyWords,
        preferredLevel: LearningLevel.beginner,
        maxQuestions: 5,
      );
      final q2 = container
          .read(quizSessionProvider)
          .questions
          .map((q) => q.word.id)
          .toSet();
      expect(q1.intersection(q2), isEmpty);

      // Matching
      final matchCtrl = container.read(matchingSessionProvider.notifier);
      matchCtrl.startRound(
        words: kStarterVocabularyWords,
        preferredLevel: LearningLevel.beginner,
        pairCount: 4,
      );
      final m1 = container
          .read(matchingSessionProvider)
          .round
          .items
          .map((i) => i.wordId)
          .toSet();
      matchCtrl.startRound(
        words: kStarterVocabularyWords,
        preferredLevel: LearningLevel.beginner,
        pairCount: 4,
      );
      final m2 = container
          .read(matchingSessionProvider)
          .round
          .items
          .map((i) => i.wordId)
          .toSet();
      expect(m1.intersection(m2), isEmpty);

      // Sentence Completion
      final sentCtrl = container.read(
        sentenceCompletionSessionProvider.notifier,
      );
      sentCtrl.startSession(
        words: kStarterVocabularyWords,
        preferredLevel: LearningLevel.beginner,
        maxQuestions: 5,
      );
      final s1 = container
          .read(sentenceCompletionSessionProvider)
          .questions
          .map((q) => q.word.id)
          .toSet();
      sentCtrl.startSession(
        words: kStarterVocabularyWords,
        preferredLevel: LearningLevel.beginner,
        maxQuestions: 5,
      );
      final s2 = container
          .read(sentenceCompletionSessionProvider)
          .questions
          .map((q) => q.word.id)
          .toSet();
      expect(s1.intersection(s2), isEmpty);
    });

    test('Matching lastMatchedWordId tracks the word just matched after an earlier miss', () async {
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(
            FakePreferencesService(),
          ),
          clockProvider.overrideWithValue(() => fixedNow),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(matchingSessionProvider.notifier);
      ctrl.startRound(
        words: kStarterVocabularyWords,
        preferredLevel: LearningLevel.beginner,
        pairCount: 3,
      );
      final items = container.read(matchingSessionProvider).round.items;
      final wordA = items[0].wordId;
      final wordB = items[1].wordId;

      // Miss A first (inserts A into firstAttemptAnswers).
      await ctrl.selectWord(wordA);
      await ctrl.selectMeaning(wordB);
      expect(
        container.read(matchingSessionProvider).lastFeedbackCorrect,
        isFalse,
      );

      // Match B (inserts B as last key in firstAttemptAnswers).
      await ctrl.selectWord(wordB);
      await ctrl.selectMeaning(wordB);
      expect(container.read(matchingSessionProvider).lastMatchedWordId, wordB);

      // Match A later: lastMatchedWordId must be A, NOT B.
      await ctrl.selectWord(wordA);
      await ctrl.selectMeaning(wordA);
      expect(container.read(matchingSessionProvider).lastMatchedWordId, wordA);
    });

    test(
      'Quiz records distinct correct and incorrect exposure outcomes on finish',
      () async {
        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(
              FakePreferencesService(),
            ),
            clockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        addTearDown(container.dispose);

        final ctrl = container.read(quizSessionProvider.notifier);
        ctrl.startQuiz(
          words: kStarterVocabularyWords,
          preferredLevel: LearningLevel.beginner,
          maxQuestions: 2,
        );
        final questions = container.read(quizSessionProvider).questions;

        // Answer Q1 correctly, Q2 incorrectly.
        ctrl.submitAnswer(questions[0].correctOptionId);
        await ctrl.advanceOrFinish();
        final wrongOpt = questions[1].options
            .firstWhere((o) => o.id != questions[1].correctOptionId)
            .id;
        ctrl.submitAnswer(wrongOpt);
        await ctrl.advanceOrFinish();

        final exposures = container.read(vocabularyExposureProvider);
        expect(
          exposures[VocabularyExposureRecord.keyFor(
                questions[0].word.id,
                ExposureActivityType.mcq,
              )]!
              .lastOutcome,
          ExposureOutcome.correct,
        );
        expect(
          exposures[VocabularyExposureRecord.keyFor(
                questions[1].word.id,
                ExposureActivityType.mcq,
              )]!
              .lastOutcome,
          ExposureOutcome.incorrect,
        );
      },
    );

    testWidgets(
      'PracticeHomeScreen places Progress and history under Progress above Preferences',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(
                FakePreferencesService(hasCompletedOnboarding: true),
              ),
              ttsServiceProvider.overrideWithValue(FakeTtsService()),
              speechRecognitionServiceProvider.overrideWithValue(
                FakeSpeechRecognitionService(),
              ),
              clockProvider.overrideWithValue(() => fixedNow),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const PracticeHomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final scrollable = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          find.text('Preferences'),
          200,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Progress'),
          -120,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();
        final prefsFinder = find.text('Preferences');
        if (prefsFinder.evaluate().isEmpty) {
          await tester.drag(scrollable, const Offset(0, -140));
          await tester.pumpAndSettle();
        }

        final progressHeaderDy = tester.getTopLeft(find.text('Progress')).dy;
        final progressCardDy = tester
            .getTopLeft(find.text('Progress and history'))
            .dy;
        final prefsHeaderDy = tester.getTopLeft(find.text('Preferences')).dy;

        expect(progressHeaderDy, lessThan(progressCardDy));
        expect(progressCardDy, lessThan(prefsHeaderDy));
      },
    );

    testWidgets(
      'SpeakingHomeScreen recent tile shows structured mode label and muted color on differs',
      (tester) async {
        final prefs = FakePreferencesService(hasCompletedOnboarding: true);
        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(prefs),
            ttsServiceProvider.overrideWithValue(FakeTtsService()),
            speechRecognitionServiceProvider.overrideWithValue(
              FakeSpeechRecognitionService(),
            ),
            clockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(speakingAttemptsProvider.notifier)
            .saveAttempt(
              SpeakingAttempt(
                attemptId: 'audit_int_1',
                exerciseId: 'int_001',
                exerciseType: SpeakingExerciseType.conversation,
                structuredMode: StructuredSpeakingMode.interviewPractice,
                exerciseTitle: 'Tell me about yourself',
                learningLevel: LearningLevel.beginner,
                expectedText: 'Tell me about yourself.',
                recognizedText: 'I am a software engineer',
                timestamp: fixedNow,
                transcriptionMatched: null,
                completed: true,
                sessionId: 'ss_audit',
              ),
            );
        await container
            .read(speakingAttemptsProvider.notifier)
            .saveAttempt(
              SpeakingAttempt(
                attemptId: 'audit_word_1',
                exerciseId: 'speak_word_005',
                exerciseType: SpeakingExerciseType.wordPronunciation,
                learningLevel: LearningLevel.beginner,
                expectedText: 'clarify',
                recognizedText: 'classify',
                timestamp: fixedNow.add(const Duration(minutes: 1)),
                transcriptionMatched: false,
                completed: true,
                sessionId: 'ss_audit_word',
              ),
            );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const SpeakingHomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Transcription differs'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Interview Practice'), findsWidgets);
        final differsText = tester.widget<Text>(
          find.text('Transcription differs'),
        );
        expect(differsText.style?.color, isNot(AppColors.primary));
      },
    );
  });
}
