import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/app/app.dart';
import 'package:lexivora/app/theme/app_spacing.dart';
import 'package:lexivora/features/practice/data/local_practice_repository.dart';
import 'package:lexivora/features/practice/data/local_quiz_attempt_repository.dart';
import 'package:lexivora/features/practice/domain/progress_aggregator.dart';
import 'package:lexivora/features/practice/domain/quiz_models.dart';
import 'package:lexivora/features/practice/domain/review_record.dart';
import 'package:lexivora/features/vocabulary/data/local_vocabulary_seed.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

QuizAttempt _makeAttempt({
  required String attemptId,
  required String quizId,
  required DateTime completedAt,
  required List<bool> results,
}) {
  final answers = [
    for (var i = 0; i < results.length; i++)
      QuizAnswer(
        questionId: 'q_$i',
        wordId: 'w_$i',
        word: 'word$i',
        selectedOptionId: results[i] ? 'a' : 'b',
        selectedLabel: results[i] ? 'Correct meaning $i' : 'Wrong meaning $i',
        correctOptionId: 'a',
        correctLabel: 'Correct meaning $i',
        isCorrect: results[i],
        explanation: 'Explanation $i',
      ),
  ];
  final score = results.where((r) => r).length;
  return QuizAttempt(
    attemptId: attemptId,
    quizId: quizId,
    completedAt: completedAt,
    score: score,
    totalQuestions: results.length,
    answers: answers,
  );
}

void main() {
  const aggregator = ProgressAggregator();
  final fixedNow = DateTime(2026, 12, 27, 15, 0);

  group('ProgressAggregator', () {
    test('handles empty progress state without misleading 0% accuracy', () {
      final snapshot = aggregator.build(
        allWords: kStarterVocabularyWords,
        reviewRecords: const {},
        attempts: const [],
        todayLearnedCount: 0,
        now: fixedNow,
      );

      expect(snapshot.hasAnyActivity, isFalse);
      expect(snapshot.totalSessions, 0);
      expect(snapshot.overallAccuracy, isNull);
      expect(snapshot.overallAccuracyPercent, isNull);
      expect(snapshot.mcqPerformance.accuracy, isNull);
      expect(snapshot.matchingPerformance.accuracy, isNull);
      expect(snapshot.sentencePerformance.accuracy, isNull);
      expect(snapshot.flashcardStats.reviewedWords, 0);
      expect(snapshot.flashcardStats.totalReviews, 0);
      expect(snapshot.recentDailyActivity.length, 7);
      expect(
        snapshot.recentDailyActivity.every((day) => day.sessionCount == 0),
        isTrue,
      );
      expect(snapshot.sessionHistory, isEmpty);
    });

    test('aggregates all 4 activities separately, deduplicates attempts, and groups dates', () {
      final mcq = _makeAttempt(
        attemptId: 'att_mcq',
        quizId: 'mcq_2026-12-27_intermediate',
        completedAt: DateTime(2026, 12, 27, 12, 0),
        results: [true, true, true, false], // 3/4 = 75%
      );
      final matching = _makeAttempt(
        attemptId: 'att_match',
        quizId: 'match_2026-12-25_intermediate',
        completedAt: DateTime(2026, 12, 25, 18, 0),
        results: [true, false], // 1/2 = 50%
      );
      final sentence = _makeAttempt(
        attemptId: 'att_sc',
        quizId: 'sentence_2026-12-27_intermediate',
        completedAt: DateTime(2026, 12, 27, 14, 0),
        results: [true, true], // 2/2 = 100%
      );

      final reviews = {
        'word_001': ReviewRecord(
          wordId: 'word_001',
          timesReviewed: 3,
          repetitions: 2,
          intervalDays: 3,
          lapses: 1,
          nextReviewAt: DateTime(2026, 12, 30),
        ),
        'word_002': ReviewRecord(
          wordId: 'word_002',
          timesReviewed: 1,
          repetitions: 1,
          intervalDays: 1,
          nextReviewAt: DateTime(2026, 12, 27), // due today
        ),
      };

      // Pass duplicate `mcq` to confirm deduplication.
      final snapshot = aggregator.build(
        allWords: kStarterVocabularyWords,
        reviewRecords: reviews,
        attempts: [mcq, mcq, matching, sentence],
        todayLearnedCount: 4,
        now: fixedNow,
      );

      // Flashcard stats strictly separated from quiz attempts.
      expect(snapshot.flashcardStats.reviewedWords, 2);
      expect(snapshot.flashcardStats.totalReviews, 4);
      expect(snapshot.flashcardStats.totalLapses, 1);
      expect(snapshot.flashcardStats.dueNowCount, 1);
      expect(snapshot.flashcardStats.scheduledCount, 1);
      expect(snapshot.todayLearnedCount, 4);

      // Exactly 3 distinct practice sessions (duplicate ignored).
      expect(snapshot.totalSessions, 3);
      expect(snapshot.totalCorrectAnswers, 6);
      expect(snapshot.totalScoredQuestions, 8);
      expect(snapshot.overallAccuracyPercent, 75);

      expect(snapshot.mcqPerformance.sessionCount, 1);
      expect(snapshot.mcqPerformance.accuracyPercent, 75);
      expect(snapshot.matchingPerformance.sessionCount, 1);
      expect(snapshot.matchingPerformance.accuracyPercent, 50);
      expect(snapshot.sentencePerformance.sessionCount, 1);
      expect(snapshot.sentencePerformance.accuracyPercent, 100);

      // History ordered newest-first.
      expect(snapshot.sessionHistory.map((a) => a.attemptId).toList(), [
        'att_sc',
        'att_mcq',
        'att_match',
      ]);

      // Trend ordered oldest-first.
      expect(snapshot.accuracyTrend.map((a) => a.attemptId).toList(), [
        'att_match',
        'att_mcq',
        'att_sc',
      ]);

      // Recent 7 days: Dec 25 has 1, Dec 26 has 0, Dec 27 has 2.
      final byKey = {
        for (final d in snapshot.recentDailyActivity) d.dateKey: d.sessionCount,
      };
      expect(byKey['2026-12-25'], 1);
      expect(byKey['2026-12-26'], 0);
      expect(byKey['2026-12-27'], 2);
    });

    test('computes weighted overall accuracy, ignores zero-question sessions, and derives catalog denominator dynamically', () {
      final oneOfOne = _makeAttempt(
        attemptId: 'att_1',
        quizId: 'mcq_2026-12-27_intermediate',
        completedAt: DateTime(2026, 12, 27, 9),
        results: [true], // 100%
      );
      final zeroOfNine = _makeAttempt(
        attemptId: 'att_2',
        quizId: 'mcq_2026-12-27_intermediate',
        completedAt: DateTime(2026, 12, 27, 11),
        results: List.filled(9, false), // 0%
      );
      final emptyAttempt = QuizAttempt(
        attemptId: 'att_empty',
        quizId: 'mcq_2026-12-27_intermediate',
        completedAt: DateTime(2026, 12, 27, 12),
        score: 0,
        totalQuestions: 0,
        answers: const [],
      );

      final snapshot = aggregator.build(
        allWords: kStarterVocabularyWords.take(4).toList(),
        reviewRecords: const {},
        attempts: [oneOfOne, zeroOfNine, emptyAttempt],
        todayLearnedCount: 0,
        now: fixedNow,
      );

      expect(snapshot.flashcardStats.totalCatalogWords, 4);
      expect(snapshot.totalSessions, 2);
      expect(snapshot.totalCorrectAnswers, 1);
      expect(snapshot.totalScoredQuestions, 10);
      // Weighted overall accuracy = 1/10 = 10%, NOT average (50%).
      expect(snapshot.overallAccuracyPercent, 10);
    });

    test(
      'handles midnight, month, and year transitions across 7 consecutive days',
      () {
        final newYearNow = DateTime(2027, 1, 2, 0, 1);
        final dec31Late = _makeAttempt(
          attemptId: 'att_dec31',
          quizId: 'mcq_2026-12-31_intermediate',
          completedAt: DateTime(2026, 12, 31, 23, 59),
          results: [true, true],
        );
        final jan01Early = _makeAttempt(
          attemptId: 'att_jan01',
          quizId: 'match_2027-01-01_intermediate',
          completedAt: DateTime(2027, 1, 1, 0, 1),
          results: [true, false],
        );

        final snapshot = aggregator.build(
          allWords: kStarterVocabularyWords,
          reviewRecords: const {},
          attempts: [dec31Late, jan01Early],
          todayLearnedCount: 0,
          now: newYearNow,
        );

        expect(snapshot.recentDailyActivity.map((d) => d.dateKey).toList(), [
          '2026-12-27',
          '2026-12-28',
          '2026-12-29',
          '2026-12-30',
          '2026-12-31',
          '2027-01-01',
          '2027-01-02',
        ]);
        expect(
          snapshot.recentDailyActivity.map((d) => d.sessionCount).toList(),
          [0, 0, 0, 0, 1, 1, 0],
        );
      },
    );
  });

  group('Phase 03E Progress Dashboard & History UI', () {
    testWidgets('displays empty state cleanly when no practice data exists', (
      tester,
    ) async {
      final prefs = FakePreferencesService(
        hasCompletedOnboarding: true,
        displayName: 'Asha',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesServiceProvider.overrideWithValue(prefs),
            ttsServiceProvider.overrideWithValue(FakeTtsService()),
            clockProvider.overrideWithValue(() => fixedNow),
          ],
          child: const LexivoraApp(),
        ),
      );
      await tester.pump(AppMotion.splashDelay);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Practice'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Progress and history'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Progress and history'));
      await tester.pumpAndSettle();

      expect(find.text('Progress'), findsOneWidget);
      expect(find.text('—'), findsWidgets); // no misleading 0%
      await tester.scrollUntilVisible(
        find.text('No completed practice sessions yet'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      expect(find.text('No completed practice sessions yet'), findsOneWidget);
    });

    testWidgets(
      'opens persisted session detail from history and renders cleanly on 360x640 at 1.3x',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final prefs = FakePreferencesService(
          hasCompletedOnboarding: true,
          displayName: 'Asha',
        );
        final practiceRepo = LocalPracticeRepository(preferencesService: prefs);
        await practiceRepo.saveReviewRecord(
          ReviewRecord(
            wordId: 'word_001',
            timesReviewed: 2,
            repetitions: 2,
            intervalDays: 3,
            nextReviewAt: DateTime(2026, 12, 30),
          ),
        );

        final attemptRepo = LocalQuizAttemptRepository(
          preferencesService: prefs,
        );
        await attemptRepo.saveAttempt(
          _makeAttempt(
            attemptId: 'att_detail',
            quizId: 'mcq_2026-12-27_intermediate',
            completedAt: DateTime(2026, 12, 27, 13, 30),
            results: [true, false],
          ),
        );

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 640),
              textScaler: TextScaler.linear(1.3),
              disableAnimations: true,
            ),
            child: ProviderScope(
              overrides: [
                preferencesServiceProvider.overrideWithValue(prefs),
                ttsServiceProvider.overrideWithValue(FakeTtsService()),
                clockProvider.overrideWithValue(() => fixedNow),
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
          find.text('Progress and history'),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Progress and history'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.scrollUntilVisible(
          find.text('Completed · 1/2 (50%)'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Completed · 1/2 (50%)'));
        await tester.pumpAndSettle();

        expect(find.text('Session details'), findsOneWidget);
        expect(find.text('1 / 2'), findsOneWidget);
        expect(find.text('50%'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Correct: Correct meaning 1'),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        expect(find.text('Correct: Correct meaning 1'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'surfaces recoverable StorageFailure when stored quiz JSON is corrupt',
      (tester) async {
        final prefs = FakePreferencesService(
          hasCompletedOnboarding: true,
          displayName: 'Asha',
        );
        await prefs.savePracticeAttemptsJson('{corrupt');

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(prefs),
              ttsServiceProvider.overrideWithValue(FakeTtsService()),
              clockProvider.overrideWithValue(() => fixedNow),
            ],
            child: const LexivoraApp(),
          ),
        );
        await tester.pump(AppMotion.splashDelay);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Practice'));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Progress and history'),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Progress and history'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Saved quiz history could not be read.'),
          findsOneWidget,
        );
        expect(prefs.getPracticeAttemptsJson(), '{corrupt');
      },
    );
  });
}
