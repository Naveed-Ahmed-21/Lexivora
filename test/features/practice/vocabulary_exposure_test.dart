import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/features/practice/application/matching_providers.dart';
import 'package:lexivora/features/practice/application/quiz_providers.dart';
import 'package:lexivora/features/practice/application/sentence_completion_providers.dart';
import 'package:lexivora/features/practice/application/vocabulary_exposure_providers.dart';
import 'package:lexivora/features/practice/data/local_vocabulary_exposure_repository.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/features/practice/domain/matching_generator.dart';
import 'package:lexivora/features/practice/domain/quiz_generator.dart';
import 'package:lexivora/features/practice/domain/review_record.dart';
import 'package:lexivora/features/practice/domain/sentence_completion_generator.dart';
import 'package:lexivora/features/practice/domain/spaced_repetition_scheduler.dart';
import 'package:lexivora/features/practice/domain/vocabulary_exposure.dart';
import 'package:lexivora/features/speaking/application/speaking_providers.dart';
import 'package:lexivora/features/speaking/domain/speaking_exercise_generator.dart';
import 'package:lexivora/features/speaking/domain/speaking_models.dart';
import 'package:lexivora/features/vocabulary/data/local_vocabulary_repository.dart';
import 'package:lexivora/features/vocabulary/data/local_vocabulary_seed.dart';
import 'package:lexivora/features/vocabulary/domain/vocabulary_word.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

void main() {
  final baseNow = DateTime(2026, 12, 30, 10, 0);

  group('VocabularyExposureRecord & LocalVocabularyExposureRepository', () {
    test('rejects malformed entries and preserves corrupt root JSON', () async {
      final prefs = FakePreferencesService();
      const corrupt = '{invalid json';
      await prefs.saveVocabularyExposureJson(corrupt);

      final repo = LocalVocabularyExposureRepository(preferencesService: prefs);
      expect(() => repo.readRecordsSync(), throwsA(isA<StorageFailure>()));
      expect(prefs.getVocabularyExposureJson(), corrupt);

      await expectLater(
        repo.recordExposures(
          itemIds: const ['word_001'],
          activityType: ExposureActivityType.mcq,
          now: baseNow,
          sessionId: 's1',
        ),
        throwsA(isA<StorageFailure>()),
      );
      expect(prefs.getVocabularyExposureJson(), corrupt);

      // Valid list with malformed sibling entries skips only bad entries.
      await prefs.saveVocabularyExposureJson(
        '[{"itemId":"word_001","activityType":"mcq","lastExposedAt":"2026-12-30T10:00:00.000","recentExposureCount":1},'
        '{"itemId":"","activityType":"mcq","lastExposedAt":"2026-12-30T10:00:00.000","recentExposureCount":1},'
        '{"itemId":"word_002","activityType":"unknown","lastExposedAt":"2026-12-30T10:00:00.000","recentExposureCount":1},'
        '{"itemId":"word_003","activityType":"mcq","lastExposedAt":"bad-date","recentExposureCount":1},'
        '{"itemId":"word_004","activityType":"mcq","lastExposedAt":"2026-12-30T10:00:00.000","recentExposureCount":0},'
        '"not-a-map"]',
      );

      final parsed = repo.readRecordsSync();
      expect(parsed.length, 1);
      expect(
        parsed.containsKey(
          VocabularyExposureRecord.keyFor('word_001', ExposureActivityType.mcq),
        ),
        isTrue,
      );
    });

    test('serializes concurrent writes without losing updates', () async {
      final prefs = FakePreferencesService();
      final repo = LocalVocabularyExposureRepository(preferencesService: prefs);

      await Future.wait([
        repo.recordExposures(
          itemIds: const ['word_001', 'word_002'],
          activityType: ExposureActivityType.mcq,
          now: baseNow,
          sessionId: 's_mcq',
        ),
        repo.recordExposures(
          itemIds: const ['word_003', 'word_004'],
          activityType: ExposureActivityType.matching,
          now: baseNow,
          sessionId: 's_match',
        ),
        repo.recordExposures(
          itemIds: const ['word_005'],
          activityType: ExposureActivityType.wordPronunciation,
          now: baseNow,
          sessionId: 's_speak',
        ),
      ]);

      final loaded = repo.readRecordsSync();
      expect(loaded.length, 5);
    });

    test('marks session completion without double-counting exposure', () async {
      final prefs = FakePreferencesService();
      final repo = LocalVocabularyExposureRepository(preferencesService: prefs);

      await repo.recordExposures(
        itemIds: const ['word_001'],
        activityType: ExposureActivityType.mcq,
        now: baseNow,
        sessionId: 'session_1',
        markCompleted: false,
      );
      final completed = await repo.recordExposures(
        itemIds: const ['word_001'],
        activityType: ExposureActivityType.mcq,
        now: baseNow.add(const Duration(minutes: 2)),
        sessionId: 'session_1',
        markCompleted: true,
      );

      final record =
          completed[VocabularyExposureRecord.keyFor(
            'word_001',
            ExposureActivityType.mcq,
          )]!;
      expect(record.recentExposureCount, 1);
      expect(record.lastCompletedAt, baseNow.add(const Duration(minutes: 2)));
    });
  });

  group('VocabularyExposurePolicy cooldowns, priority & rotation', () {
    test('prioritizes unseen words across activities, preserves level & SR due words, and reuses after cooldown', () {
      final beginnerWords = kStarterVocabularyWords
          .where((w) => w.difficulty == WordDifficulty.beginner)
          .take(12)
          .toList();
      final practiced = beginnerWords.take(5).map((w) => w.id).toList();
      final dueWord = beginnerWords[1];

      final exposure = VocabularyExposurePolicy.applyExposures(
        current: const {},
        itemIds: practiced,
        activityType: ExposureActivityType.wordPronunciation,
        now: baseNow,
        sessionId: 'wp_1',
      );

      // Cross-activity selection avoids practiced words while still keeping
      // due SR items at the front and staying strictly Beginner.
      final ranked = VocabularyExposurePolicy.rankWords(
        words: kStarterVocabularyWords,
        activityType: ExposureActivityType.mcq,
        seedKey: 'seed_1',
        preferredDifficulty: WordDifficulty.beginner,
        exposureRecords: exposure,
        now: baseNow.add(const Duration(hours: 1)),
        dueWordIds: {dueWord.id},
      );
      expect(ranked.first.id, dueWord.id);
      expect(ranked.first.difficulty, WordDifficulty.beginner);
      final topNonDue = ranked.skip(1).take(10).map((w) => w.id).toSet();
      expect(topNonDue.intersection(practiced.toSet()), isEmpty);

      // Never permanently excludes words even when every candidate is in cooldown.
      final allExposed = VocabularyExposurePolicy.applyExposures(
        current: const {},
        itemIds: beginnerWords.map((w) => w.id),
        activityType: ExposureActivityType.mcq,
        now: baseNow,
        sessionId: 'mcq_all',
      );
      final fallbackRanked = VocabularyExposurePolicy.rankWords(
        words: beginnerWords,
        activityType: ExposureActivityType.mcq,
        seedKey: 'seed_2',
        preferredDifficulty: WordDifficulty.beginner,
        exposureRecords: allExposed,
        now: baseNow.add(const Duration(hours: 2)),
      );
      expect(fallbackRanked.length, beginnerWords.length);
      expect(fallbackRanked.map((w) => w.id).toSet().length, 12);

      // After same-activity cooldown (24h+) and rolling window (7d+), count resets.
      final afterWindow = VocabularyExposurePolicy.applyExposures(
        current: exposure,
        itemIds: [practiced.first],
        activityType: ExposureActivityType.wordPronunciation,
        now: baseNow.add(const Duration(days: 8)),
        sessionId: 'wp_2',
      );
      final refreshed =
          afterWindow[VocabularyExposureRecord.keyFor(
            practiced.first,
            ExposureActivityType.wordPronunciation,
          )]!;
      expect(refreshed.recentExposureCount, 1);
    });

    test('rotates consecutive sessions cleanly across all practice and speaking activities', () async {
      final prefs = FakePreferencesService();
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(() => baseNow),
          speechRecognitionServiceProvider.overrideWithValue(
            FakeSpeechRecognitionService(),
          ),
          ttsServiceProvider.overrideWithValue(FakeTtsService()),
        ],
      );
      addTearDown(container.dispose);

      // 1. Word Pronunciation back-to-back sessions on the same fixed clock.
      final speakingCtrl = container.read(speakingSessionProvider.notifier);
      await speakingCtrl.startSession(
        type: SpeakingExerciseType.wordPronunciation,
        words: kStarterVocabularyWords,
        preferredLevel: LearningLevel.intermediate,
        maxCount: 5,
      );
      final wp1 = container
          .read(speakingSessionProvider)
          .exercises
          .map((e) => e.wordId!)
          .toSet();
      expect(wp1.length, 5);

      await speakingCtrl.startSession(
        type: SpeakingExerciseType.wordPronunciation,
        words: kStarterVocabularyWords,
        preferredLevel: LearningLevel.intermediate,
        maxCount: 5,
      );
      final wp2 = container
          .read(speakingSessionProvider)
          .exercises
          .map((e) => e.wordId!)
          .toSet();
      expect(wp2.length, 5);
      expect(wp1.intersection(wp2), isEmpty);

      // 2. Sentence Speaking avoids words already practiced in Word Pronunciation.
      await speakingCtrl.startSession(
        type: SpeakingExerciseType.sentenceSpeaking,
        words: kStarterVocabularyWords,
        preferredLevel: LearningLevel.intermediate,
        maxCount: 5,
      );
      final ss1 = container
          .read(speakingSessionProvider)
          .exercises
          .map((e) => e.wordId!)
          .toSet();
      expect(ss1.length, 5);
      expect(ss1.intersection(wp1), isEmpty);
      expect(ss1.intersection(wp2), isEmpty);

      // 3. Conversation prompts rotate cleanly across consecutive sessions.
      await speakingCtrl.startSession(
        type: SpeakingExerciseType.conversation,
        words: kStarterVocabularyWords,
        preferredLevel: LearningLevel.beginner,
        maxCount: 5,
      );
      final conv1 = container
          .read(speakingSessionProvider)
          .exercises
          .map((e) => e.id)
          .toSet();
      await speakingCtrl.startSession(
        type: SpeakingExerciseType.conversation,
        words: kStarterVocabularyWords,
        preferredLevel: LearningLevel.beginner,
        maxCount: 5,
      );
      final conv2 = container
          .read(speakingSessionProvider)
          .exercises
          .map((e) => e.id)
          .toSet();
      expect(conv1.intersection(conv2), isEmpty);

      // 4. MCQ consecutive sessions rotate & avoid recent speaking words.
      final quizCtrl = container.read(quizSessionProvider.notifier);
      quizCtrl.startQuiz(
        words: kStarterVocabularyWords,
        preferredLevel: LearningLevel.intermediate,
        maxQuestions: 10,
      );
      final q1 = container
          .read(quizSessionProvider)
          .questions
          .map((q) => q.word.id)
          .toSet();
      expect(q1.length, 10);
      expect(q1.intersection(wp1), isEmpty);

      quizCtrl.startQuiz(
        words: kStarterVocabularyWords,
        preferredLevel: LearningLevel.intermediate,
        maxQuestions: 10,
      );
      final q2 = container
          .read(quizSessionProvider)
          .questions
          .map((q) => q.word.id)
          .toSet();
      expect(q2.length, 10);
      expect(q1.intersection(q2), isEmpty);

      // 5. Matching consecutive sessions rotate cleanly.
      final matchCtrl = container.read(matchingSessionProvider.notifier);
      matchCtrl.startRound(
        words: kStarterVocabularyWords,
        preferredLevel: LearningLevel.intermediate,
        pairCount: 5,
      );
      final m1 = container
          .read(matchingSessionProvider)
          .round
          .items
          .map((i) => i.wordId)
          .toSet();
      matchCtrl.startRound(
        words: kStarterVocabularyWords,
        preferredLevel: LearningLevel.intermediate,
        pairCount: 5,
      );
      final m2 = container
          .read(matchingSessionProvider)
          .round
          .items
          .map((i) => i.wordId)
          .toSet();
      expect(m1.intersection(m2), isEmpty);
      expect(m1.intersection(q1), isEmpty);

      // 6. Sentence Completion consecutive sessions rotate cleanly.
      final scCtrl = container.read(sentenceCompletionSessionProvider.notifier);
      scCtrl.startSession(
        words: kStarterVocabularyWords,
        preferredLevel: LearningLevel.intermediate,
        maxQuestions: 8,
      );
      final sc1 = container
          .read(sentenceCompletionSessionProvider)
          .questions
          .map((q) => q.word.id)
          .toSet();
      scCtrl.startSession(
        words: kStarterVocabularyWords,
        preferredLevel: LearningLevel.intermediate,
        maxQuestions: 8,
      );
      final sc2 = container
          .read(sentenceCompletionSessionProvider)
          .questions
          .map((q) => q.word.id)
          .toSet();
      expect(sc1.intersection(sc2), isEmpty);

      // Ensure asynchronous persistence settles and survives simulated restart.
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final restarted = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(() => baseNow),
        ],
      );
      addTearDown(restarted.dispose);

      final persistedExposure = restarted.read(vocabularyExposureProvider);
      expect(persistedExposure, isNotEmpty);

      restarted
          .read(quizSessionProvider.notifier)
          .startQuiz(
            words: kStarterVocabularyWords,
            preferredLevel: LearningLevel.intermediate,
            maxQuestions: 10,
          );
      final q3 = restarted
          .read(quizSessionProvider)
          .questions
          .map((q) => q.word.id)
          .toSet();
      expect(q3.intersection(q1), isEmpty);
      expect(q3.intersection(q2), isEmpty);
    });

    test('daily vocabulary stays stable within a day and avoids prior days after rotation', () async {
      final prefs = FakePreferencesService();
      final repo = LocalVocabularyRepository(preferencesService: prefs);

      final day1 = await repo.getOrCreateDailySession(
        now: baseNow,
        preferredDifficulty: WordDifficulty.beginner,
      );
      final day1Again = await repo.getOrCreateDailySession(
        now: baseNow.add(const Duration(hours: 4)),
        preferredDifficulty: WordDifficulty.beginner,
      );
      expect(
        day1.words.map((w) => w.id).toList(),
        day1Again.words.map((w) => w.id).toList(),
      );

      final day2 = await repo.getOrCreateDailySession(
        now: baseNow.add(const Duration(days: 1)),
        preferredDifficulty: WordDifficulty.beginner,
      );
      expect(
        day1.words
            .map((w) => w.id)
            .toSet()
            .intersection(day2.words.map((w) => w.id).toSet()),
        isEmpty,
      );
    });

    test(
      'generators remain backward compatible when exposure records are omitted',
      () {
        const quizGen = QuizGenerator();
        const matchGen = MatchingGenerator();
        const scGen = SentenceCompletionGenerator();
        const spGen = SpeakingExerciseGenerator();

        final q1 = quizGen.generateWordToMeaningQuiz(
          words: kStarterVocabularyWords,
          seedKey: 'fixed',
          preferredLevel: LearningLevel.advanced,
          maxQuestions: 5,
        );
        final q2 = quizGen.generateWordToMeaningQuiz(
          words: kStarterVocabularyWords,
          seedKey: 'fixed',
          preferredLevel: LearningLevel.advanced,
          maxQuestions: 5,
        );
        expect(
          q1.map((q) => q.word.id).toList(),
          q2.map((q) => q.word.id).toList(),
        );

        final m = matchGen.generateRound(
          words: kStarterVocabularyWords,
          seedKey: 'fixed_m',
          preferredLevel: LearningLevel.beginner,
          pairCount: 5,
        );
        expect(m.pairCount, 5);

        final sc = scGen.generateQuestions(
          words: kStarterVocabularyWords,
          seedKey: 'fixed_sc',
          preferredLevel: LearningLevel.intermediate,
          maxQuestions: 5,
        );
        expect(sc.length, 5);

        final conv = spGen.getConversationExercises(
          preferredLevel: LearningLevel.beginner,
          maxCount: 5,
        );
        expect(conv.length, 5);
      },
    );
  });

  group('Flashcard SpacedRepetitionScheduler interval verification', () {
    const scheduler = SpacedRepetitionScheduler();

    test('first review yields Again=0d, Hard=1d (lower ease), Good=1d, Easy=4d; second review diverges strictly', () {
      final again = scheduler.scheduleNext(
        wordId: 'w1',
        current: null,
        rating: ReviewRating.again,
        now: baseNow,
      );
      final hard = scheduler.scheduleNext(
        wordId: 'w1',
        current: null,
        rating: ReviewRating.hard,
        now: baseNow,
      );
      final good = scheduler.scheduleNext(
        wordId: 'w1',
        current: null,
        rating: ReviewRating.good,
        now: baseNow,
      );
      final easy = scheduler.scheduleNext(
        wordId: 'w1',
        current: null,
        rating: ReviewRating.easy,
        now: baseNow,
      );

      expect(again.intervalDays, 0);
      expect(again.lapses, 1);
      expect(hard.intervalDays, 1);
      expect(good.intervalDays, 1);
      expect(easy.intervalDays, 4);
      expect(hard.easeFactor, lessThan(good.easeFactor));
      expect(good.easeFactor, lessThan(easy.easeFactor));

      // Second review (after Good on day 1): Hard (1d) < Good (3d) < Easy (4d).
      final nextDay = baseNow.add(const Duration(days: 1));
      final hard2 = scheduler.scheduleNext(
        wordId: 'w1',
        current: good,
        rating: ReviewRating.hard,
        now: nextDay,
      );
      final good2 = scheduler.scheduleNext(
        wordId: 'w1',
        current: good,
        rating: ReviewRating.good,
        now: nextDay,
      );
      final easy2 = scheduler.scheduleNext(
        wordId: 'w1',
        current: good,
        rating: ReviewRating.easy,
        now: nextDay,
      );

      expect(hard2.intervalDays, 1);
      expect(good2.intervalDays, 3);
      expect(easy2.intervalDays, greaterThan(good2.intervalDays));
      expect(hard2.intervalDays, lessThan(good2.intervalDays));
    });
  });
}
