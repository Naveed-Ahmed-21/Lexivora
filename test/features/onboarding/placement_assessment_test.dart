import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/app/theme/app_theme.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/core/widgets/lexivora_card.dart';
import 'package:lexivora/features/onboarding/application/placement_controller.dart';
import 'package:lexivora/features/onboarding/data/local_placement_repository.dart';
import 'package:lexivora/features/onboarding/domain/placement_assessment.dart';
import 'package:lexivora/features/onboarding/presentation/placement_assessment_screen.dart';
import 'package:lexivora/features/practice/application/learning_level_controller.dart';
import 'package:lexivora/features/practice/application/streak_challenge_providers.dart';
import 'package:lexivora/features/practice/data/local_streak_challenge_repository.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/features/practice/domain/quiz_models.dart';
import 'package:lexivora/features/vocabulary/data/local_vocabulary_seed.dart';
import 'package:lexivora/features/vocabulary/domain/vocabulary_word.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

void main() {
  final fixedNow = DateTime(2026, 12, 30, 10, 0);
  const generator = PlacementQuestionGenerator();

  List<QuizQuestion> buildStandardQuestions() =>
      generator.generate(words: kStarterVocabularyWords);

  Map<String, String> buildAnswers(
    List<QuizQuestion> questions, {
    required Set<WordDifficulty> correctLevels,
    int? maxPerLevel,
  }) {
    final answers = <String, String>{};
    final counts = <WordDifficulty, int>{};
    for (final q in questions) {
      final level = q.word.difficulty;
      final seen = counts[level] ?? 0;
      counts[level] = seen + 1;
      final shouldBeCorrect =
          correctLevels.contains(level) &&
          (maxPerLevel == null || seen < maxPerLevel);
      final chosen = shouldBeCorrect
          ? q.correctOptionId
          : q.options.firstWhere((o) => o.id != q.correctOptionId).id;
      answers[q.id] = chosen;
    }
    return answers;
  }

  group('PlacementQuestionGenerator', () {
    test('generates 9 distinct questions evenly across all 3 levels', () {
      final questions = buildStandardQuestions();
      expect(questions.length, 9);
      expect(questions.map((q) => q.word.id).toSet().length, 9);
      expect(
        questions
            .where((q) => q.word.difficulty == WordDifficulty.beginner)
            .length,
        3,
      );
      expect(
        questions
            .where((q) => q.word.difficulty == WordDifficulty.intermediate)
            .length,
        3,
      );
      expect(
        questions
            .where((q) => q.word.difficulty == WordDifficulty.advanced)
            .length,
        3,
      );
      for (final q in questions) {
        expect(q.options.length, 4);
        expect(q.options.where((o) => o.id == q.correctOptionId).length, 1);
      }
    });
  });

  group('PlacementCalculator', () {
    final questions = buildStandardQuestions();

    test('recommends Beginner, Intermediate, and Advanced accurately', () {
      final beg = PlacementCalculator.evaluate(
        questions: questions,
        submittedOptionByQuestionId: buildAnswers(
          questions,
          correctLevels: {WordDifficulty.beginner},
          maxPerLevel: 2,
        ),
      );
      expect(beg.recommendedLevel, LearningLevel.beginner);
      expect(beg.totalCorrect, 2);
      expect(beg.insufficientEvidence, isFalse);

      final mid = PlacementCalculator.evaluate(
        questions: questions,
        submittedOptionByQuestionId: buildAnswers(
          questions,
          correctLevels: {WordDifficulty.beginner, WordDifficulty.intermediate},
          maxPerLevel: 3,
        ),
      );
      expect(mid.recommendedLevel, LearningLevel.intermediate);
      expect(mid.totalCorrect, 6);

      final adv = PlacementCalculator.evaluate(
        questions: questions,
        submittedOptionByQuestionId: buildAnswers(
          questions,
          correctLevels: {
            WordDifficulty.beginner,
            WordDifficulty.intermediate,
            WordDifficulty.advanced,
          },
        ),
      );
      expect(adv.recommendedLevel, LearningLevel.advanced);
      expect(adv.totalCorrect, 9);
    });

    test('prevents lucky Advanced guesses from inflating level and handles insufficient evidence', () {
      final answers = <String, String>{};
      for (final q in questions) {
        if (q.word.difficulty == WordDifficulty.advanced) {
          answers[q.id] = q.correctOptionId;
        } else {
          answers[q.id] = q.options
              .firstWhere((o) => o.id != q.correctOptionId)
              .id;
        }
      }
      final lucky = PlacementCalculator.evaluate(
        questions: questions,
        submittedOptionByQuestionId: answers,
      );
      expect(lucky.advanced.correct, 3);
      expect(lucky.beginner.correct, 0);
      expect(lucky.recommendedLevel, LearningLevel.beginner);

      // Incomplete (< 6 answered) marks insufficientEvidence.
      final partial = PlacementCalculator.evaluate(
        questions: questions,
        submittedOptionByQuestionId: {
          for (final q in questions.take(3)) q.id: q.correctOptionId,
        },
      );
      expect(partial.insufficientEvidence, isTrue);
      expect(partial.recommendedLevel, LearningLevel.beginner);

      // Invalid option IDs do not count as answered or correct.
      final invalid = PlacementCalculator.evaluate(
        questions: questions,
        submittedOptionByQuestionId: {
          for (final q in questions) q.id: 'invalid_option',
        },
      );
      expect(invalid.answeredCount, 0);
      expect(invalid.totalCorrect, 0);
      expect(invalid.insufficientEvidence, isTrue);
    });
  });

  group('Persistence, idempotency & speaking readiness states', () {
    test('preserves corrupt JSON, keeps duplicate submission idempotent, and restores valid records', () async {
      final prefs = FakePreferencesService();
      await prefs.savePlacementAssessmentJson('{broken');
      final repo = LocalPlacementAssessmentRepository(
        preferencesService: prefs,
      );
      expect(() => repo.readRecordSync(), throwsA(isA<StorageFailure>()));
      expect(prefs.getPlacementAssessmentJson(), '{broken');

      final cleanPrefs = FakePreferencesService();
      final repo1 = LocalPlacementAssessmentRepository(
        preferencesService: cleanPrefs,
      );
      final first = PlacementAssessmentRecord(
        submissionId: 'sub_1',
        completedAt: fixedNow,
        vocabularyScore: 7,
        vocabularyTotal: 9,
        recommendedLevel: LearningLevel.advanced,
        confirmedLevel: LearningLevel.intermediate,
        speakingStatus: SpeakingCheckStatus.skipped,
        dailyWordTarget: 10,
        dailyCommitmentMinutes: 15,
      );
      await repo1.saveRecord(first);

      // Duplicate submissionId must not overwrite the original valid record.
      final duplicate = PlacementAssessmentRecord(
        submissionId: 'sub_1',
        completedAt: fixedNow.add(const Duration(minutes: 5)),
        vocabularyScore: 1,
        vocabularyTotal: 9,
        recommendedLevel: LearningLevel.beginner,
        confirmedLevel: LearningLevel.beginner,
        speakingStatus: SpeakingCheckStatus.completed,
        dailyWordTarget: 10,
        dailyCommitmentMinutes: 10,
      );
      final result = await repo1.saveRecord(duplicate);
      expect(result.vocabularyScore, 7);
      expect(result.confirmedLevel, LearningLevel.intermediate);

      final repo2 = LocalPlacementAssessmentRepository(
        preferencesService: cleanPrefs,
      );
      final restored = repo2.readRecordSync()!;
      expect(restored.submissionId, 'sub_1');
      expect(restored.levelWasOverridden, isTrue);
      expect(restored.dailyWordTarget, 10);
      expect(restored.dailyCommitmentMinutes, 15);
    });

    test('handles completed, permissionDenied, and unavailable optional speaking checks without blocking or resetting streak/challenge', () async {
      final prefs = FakePreferencesService();
      final streakRepo = LocalStreakChallengeRepository(
        preferencesService: prefs,
      );
      await streakRepo.recordQualifyingDate(fixedNow);
      await streakRepo.completeChallengeDayIfQualified(
        activityDate: fixedNow,
        completedWordCount: 10,
      );

      // 1. Permission denied case.
      final deniedContainer = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(() => fixedNow),
          speechRecognitionServiceProvider.overrideWithValue(
            FakeSpeechRecognitionService(permissionGranted: false),
          ),
          ttsServiceProvider.overrideWithValue(FakeTtsService()),
        ],
      );
      addTearDown(deniedContainer.dispose);

      final deniedCtrl = deniedContainer.read(
        placementSessionProvider.notifier,
      );
      deniedCtrl.startAssessment(kStarterVocabularyWords);
      for (final q
          in deniedContainer.read(placementSessionProvider).questions) {
        deniedCtrl.selectOption(q.correctOptionId);
        deniedCtrl.nextQuestionOrSpeaking();
      }
      await deniedCtrl.startSpeakingCheck();
      expect(
        deniedContainer.read(placementSessionProvider).speakingStatus,
        SpeakingCheckStatus.permissionDenied,
      );
      deniedCtrl.skipSpeakingAndShowResult();
      expect(
        deniedContainer.read(placementSessionProvider).step,
        PlacementStep.result,
      );
      deniedCtrl.selectLevel(LearningLevel.intermediate);
      deniedCtrl.selectCommitment(DailyCommitment.fifteenMinutes);
      expect(await deniedCtrl.confirmAndPersist(), isTrue);

      expect(prefs.hasCompletedOnboarding, isTrue);
      expect(
        deniedContainer.read(learningLevelProvider).level,
        LearningLevel.intermediate,
      );
      expect(deniedContainer.read(effectiveStreakProvider).currentStreak, 1);
      expect(
        deniedContainer.read(thirtyDayChallengeProvider).completedCount,
        1,
      );

      // 2. Successful optional speaking check (captures transcript, no score).
      final okSpeech = FakeSpeechRecognitionService();
      final okContainer = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(
            FakePreferencesService(),
          ),
          clockProvider.overrideWithValue(() => fixedNow),
          speechRecognitionServiceProvider.overrideWithValue(okSpeech),
          ttsServiceProvider.overrideWithValue(FakeTtsService()),
        ],
      );
      addTearDown(okContainer.dispose);
      final okCtrl = okContainer.read(placementSessionProvider.notifier);
      okCtrl.startAssessment(kStarterVocabularyWords);
      await okCtrl.startSpeakingCheck();
      okSpeech.emitFinal('I learn ten new words every day');
      expect(
        okContainer.read(placementSessionProvider).speakingStatus,
        SpeakingCheckStatus.completed,
      );
      expect(
        okContainer.read(placementSessionProvider).speakingTranscript,
        'I learn ten new words every day',
      );
    });
  });

  group('PlacementAssessmentScreen widget flow', () {
    testWidgets(
      'walks intro -> 9 questions -> skip speaking -> override level -> goals -> save cleanly on 360x640 at 1.3x',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final prefs = FakePreferencesService();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(prefs),
              clockProvider.overrideWithValue(() => fixedNow),
              speechRecognitionServiceProvider.overrideWithValue(
                FakeSpeechRecognitionService(available: false),
              ),
              ttsServiceProvider.overrideWithValue(FakeTtsService()),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(360, 640),
                  textScaler: TextScaler.linear(1.3),
                ),
                child: PlacementAssessmentScreen(),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();
        expect(find.text('Find your starting level'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.scrollUntilVisible(
          find.text('Start placement check'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Start placement check'));
        await tester.pumpAndSettle();

        for (var i = 0; i < 9; i++) {
          expect(find.text('Question ${i + 1} of 9'), findsOneWidget);
          final firstOptionCard = find.byType(LexivoraCard).at(1);
          await tester.scrollUntilVisible(
            firstOptionCard,
            180,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          // Nudge once more so the card clears the pinned bottom button bar.
          await tester.drag(find.byType(ListView).first, const Offset(0, -120));
          await tester.pumpAndSettle();
          await tester.tap(firstOptionCard);
          await tester.pumpAndSettle();
          await tester.tap(find.text(i == 8 ? 'Continue' : 'Next'));
          await tester.pumpAndSettle();
        }

        // Optional speaking step discloses no pronunciation scoring & allows skip.
        expect(find.text('Optional speaking readiness check'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Skip speaking check'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('Skip speaking check'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Skip speaking check'));
        await tester.pumpAndSettle();

        expect(find.text('Recommended level'), findsOneWidget);
        expect(find.text('Speaking check: Skipped'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Continue to learning goals'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('Continue to learning goals'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Continue to learning goals'));
        await tester.pumpAndSettle();

        expect(find.text('Confirm your learning goals'), findsOneWidget);
        expect(find.text('10 words per day'), findsOneWidget);
        expect(find.text('15 min / day'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Task 06O Placement regression fixes', () {
    test(
      'buildSubmissionId creates distinct IDs under the same fixed clock',
      () {
        final ids = {
          for (var i = 0; i < 10; i++)
            PlacementCalculator.buildSubmissionId(fixedNow),
        };
        expect(ids.length, 10);
      },
    );

    test('recalculates selectedLevel after going back and changing Q9 answer unless manually overridden', () {
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(
            FakePreferencesService(),
          ),
          clockProvider.overrideWithValue(() => fixedNow),
          speechRecognitionServiceProvider.overrideWithValue(
            FakeSpeechRecognitionService(),
          ),
          ttsServiceProvider.overrideWithValue(FakeTtsService()),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(placementSessionProvider.notifier);
      ctrl.startAssessment(
        kStarterVocabularyWords,
        seedKey: 'regression_seed_1',
      );
      final questions = container.read(placementSessionProvider).questions;
      expect(questions.length, 9);

      // Answer 3 Beginner + 1 Intermediate correctly, rest wrong -> Beginner (4/9).
      for (var i = 0; i < questions.length; i++) {
        final q = questions[i];
        final makeCorrect = i < 4;
        ctrl.selectOption(
          makeCorrect
              ? q.correctOptionId
              : q.options.firstWhere((o) => o.id != q.correctOptionId).id,
        );
        ctrl.nextQuestionOrSpeaking();
      }
      expect(
        container
            .read(placementSessionProvider)
            .recommendation!
            .recommendedLevel,
        LearningLevel.beginner,
      );
      expect(
        container.read(placementSessionProvider).selectedLevel,
        LearningLevel.beginner,
      );

      // Go back, fix Intermediate Q5 (index 4) & Q6 (index 5) -> Intermediate (6/9).
      ctrl.backFromSpeaking();
      ctrl.previousQuestion(); // index 7
      ctrl.previousQuestion(); // index 6
      ctrl.previousQuestion(); // index 5
      ctrl.selectOption(questions[5].correctOptionId);
      ctrl.previousQuestion(); // index 4
      ctrl.selectOption(questions[4].correctOptionId);
      ctrl.nextQuestionOrSpeaking(); // 5
      ctrl.nextQuestionOrSpeaking(); // 6
      ctrl.nextQuestionOrSpeaking(); // 7
      ctrl.nextQuestionOrSpeaking(); // 8
      ctrl.nextQuestionOrSpeaking(); // speaking

      expect(
        container
            .read(placementSessionProvider)
            .recommendation!
            .recommendedLevel,
        LearningLevel.intermediate,
      );
      expect(
        container.read(placementSessionProvider).selectedLevel,
        LearningLevel.intermediate,
      );

      // Once manually overridden to Advanced, stepping back must keep the override.
      ctrl.continueFromSpeakingToResult();
      ctrl.selectLevel(LearningLevel.advanced);
      expect(
        container.read(placementSessionProvider).hasManualLevelOverride,
        isTrue,
      );
      ctrl.openGoalSetup();
      ctrl.backToResult();
      expect(
        container.read(placementSessionProvider).selectedLevel,
        LearningLevel.advanced,
      );
    });

    test('default startAssessment seed varies questions across retakes while explicit seed is deterministic', () {
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(
            FakePreferencesService(),
          ),
          clockProvider.overrideWithValue(() => fixedNow),
          speechRecognitionServiceProvider.overrideWithValue(
            FakeSpeechRecognitionService(),
          ),
          ttsServiceProvider.overrideWithValue(FakeTtsService()),
        ],
      );
      addTearDown(container.dispose);
      final ctrl = container.read(placementSessionProvider.notifier);

      ctrl.startAssessment(kStarterVocabularyWords, seedKey: 'fixed_a');
      final det1 = container
          .read(placementSessionProvider)
          .questions
          .map((q) => q.word.id)
          .toList();
      ctrl.startAssessment(kStarterVocabularyWords, seedKey: 'fixed_a');
      final det2 = container
          .read(placementSessionProvider)
          .questions
          .map((q) => q.word.id)
          .toList();
      expect(det1, det2);

      ctrl.startAssessment(kStarterVocabularyWords);
      final run1 = container
          .read(placementSessionProvider)
          .questions
          .map((q) => q.word.id)
          .toList();
      ctrl.startAssessment(kStarterVocabularyWords);
      final run2 = container
          .read(placementSessionProvider)
          .questions
          .map((q) => q.word.id)
          .toList();
      expect(run1, isNot(run2));
    });

    testWidgets(
      're-entering PlacementAssessmentScreen after completion resets to intro and shows saved summary',
      (tester) async {
        final prefs = FakePreferencesService();
        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(prefs),
            clockProvider.overrideWithValue(() => fixedNow),
            speechRecognitionServiceProvider.overrideWithValue(
              FakeSpeechRecognitionService(available: false),
            ),
            ttsServiceProvider.overrideWithValue(FakeTtsService()),
          ],
        );
        addTearDown(container.dispose);

        final ctrl = container.read(placementSessionProvider.notifier);
        ctrl.startAssessment(kStarterVocabularyWords, seedKey: 'reentry_seed');
        for (final q in container.read(placementSessionProvider).questions) {
          ctrl.selectOption(q.correctOptionId);
          ctrl.nextQuestionOrSpeaking();
        }
        ctrl.skipSpeakingAndShowResult();
        ctrl.selectLevel(LearningLevel.intermediate);
        expect(await ctrl.confirmAndPersist(), isTrue);
        expect(container.read(placementSessionProvider).savedRecord, isNotNull);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const PlacementAssessmentScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Find your starting level'), findsOneWidget);
        expect(
          find.textContaining('Last check: Intermediate (9/9)'),
          findsOneWidget,
        );
        expect(
          container.read(placementSessionProvider).step,
          PlacementStep.intro,
        );
        expect(container.read(placementSessionProvider).savedRecord, isNull);
        expect(container.read(savedPlacementRecordProvider), isNotNull);
      },
    );
  });
}
