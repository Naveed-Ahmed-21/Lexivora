import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/features/practice/application/vocabulary_exposure_providers.dart';
import 'package:lexivora/features/practice/data/local_vocabulary_exposure_repository.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/features/practice/domain/vocabulary_exposure.dart';
import 'package:lexivora/features/speaking/application/speaking_providers.dart';
import 'package:lexivora/features/speaking/data/conversation_prompts.dart';
import 'package:lexivora/features/speaking/data/structured_speaking_exercises.dart';
import 'package:lexivora/features/speaking/domain/speaking_exercise_generator.dart';
import 'package:lexivora/features/speaking/domain/speaking_models.dart';
import 'package:lexivora/features/speaking/domain/structured_speaking_mode.dart';
import 'package:lexivora/features/vocabulary/data/local_vocabulary_seed.dart';
import 'package:lexivora/features/vocabulary/domain/vocabulary_word.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

void main() {
  final baseNow = DateTime(2026, 12, 31, 10, 0);
  const generator = SpeakingExerciseGenerator();

  group('Task 06O Speaking dataset audit & uniqueness', () {
    test('all prompt catalogs are unique, balanced, and non-empty', () {
      final allPrompts = [
        ...kConversationPrompts,
        ...kDailyConversationExercises,
        ...kInterviewPracticeExercises,
        ...kMeetingPracticeExercises,
        ...kOneMinuteSpeakingExercises,
      ];

      expect(kConversationPrompts.length, 24);
      expect(kDailyConversationExercises.length, 24);
      expect(kInterviewPracticeExercises.length, 24);
      expect(kMeetingPracticeExercises.length, 24);
      expect(kOneMinuteSpeakingExercises.length, 33);
      expect(allPrompts.length, 129);

      expect(allPrompts.map((p) => p.id).toSet().length, allPrompts.length);
      expect(
        allPrompts.map((p) => p.title.trim().toLowerCase()).toSet().length,
        allPrompts.length,
      );
      expect(
        allPrompts.map((p) => p.targetText.trim().toLowerCase()).toSet().length,
        allPrompts.length,
      );

      for (final level in LearningLevel.values) {
        expect(
          kConversationPrompts.where((p) => p.difficulty == level).length,
          8,
        );
        expect(
          kDailyConversationExercises
              .where((p) => p.difficulty == level)
              .length,
          8,
        );
        expect(
          kInterviewPracticeExercises
              .where((p) => p.difficulty == level)
              .length,
          8,
        );
        expect(
          kMeetingPracticeExercises.where((p) => p.difficulty == level).length,
          8,
        );
        expect(
          kOneMinuteSpeakingExercises
              .where((p) => p.difficulty == level)
              .length,
          11,
        );
      }
    });
  });

  group('Task 06O Question rotation & learning-aware repetition', () {
    test(
      'conversation and structured generators rotate even with empty exposure',
      () {
        final convA = generator.getConversationExercises(
          preferredLevel: LearningLevel.beginner,
          seedKey: 'seed_a',
          maxCount: 5,
        );
        final convB = generator.getConversationExercises(
          preferredLevel: LearningLevel.beginner,
          seedKey: 'seed_b',
          maxCount: 5,
        );
        expect(convA.map((e) => e.id).toSet().length, 5);
        expect(convB.map((e) => e.id).toSet().length, 5);
        expect(
          convA.map((e) => e.id).toList(),
          isNot(convB.map((e) => e.id).toList()),
        );

        final dailyA = generator.getStructuredExercises(
          mode: StructuredSpeakingMode.dailyConversation,
          levelFilter: LearningLevel.intermediate,
          seedKey: 'seed_a',
          maxCount: 5,
        );
        final dailyB = generator.getStructuredExercises(
          mode: StructuredSpeakingMode.dailyConversation,
          levelFilter: LearningLevel.intermediate,
          seedKey: 'seed_b',
          maxCount: 5,
        );
        expect(
          dailyA.every((e) => e.difficulty == LearningLevel.intermediate),
          isTrue,
        );
        expect(
          dailyA.map((e) => e.id).toList(),
          isNot(dailyB.map((e) => e.id).toList()),
        );
      },
    );

    test('defers correctly completed words, spaces incorrect revisions, and prioritizes unseen first', () {
      final words = kStarterVocabularyWords
          .where((w) => w.difficulty == WordDifficulty.beginner)
          .take(4)
          .toList();
      final unseenWord = words[0];
      final correctRecentWord = words[1];
      final incorrectImmediateWord = words[2];
      final incorrectDueWord = words[3];

      var records = <String, VocabularyExposureRecord>{};
      records = VocabularyExposurePolicy.applyExposures(
        current: records,
        itemIds: [correctRecentWord.id],
        activityType: ExposureActivityType.wordPronunciation,
        now: baseNow.subtract(const Duration(minutes: 30)),
        sessionId: 's_correct',
        markCompleted: true,
        outcome: ExposureOutcome.correct,
      );
      records = VocabularyExposurePolicy.applyExposures(
        current: records,
        itemIds: [incorrectImmediateWord.id],
        activityType: ExposureActivityType.wordPronunciation,
        now: baseNow.subtract(const Duration(minutes: 10)),
        sessionId: 's_miss_now',
        markCompleted: true,
        outcome: ExposureOutcome.incorrect,
      );
      records = VocabularyExposurePolicy.applyExposures(
        current: records,
        itemIds: [incorrectDueWord.id],
        activityType: ExposureActivityType.wordPronunciation,
        now: baseNow.subtract(const Duration(hours: 3)),
        sessionId: 's_miss_due',
        markCompleted: true,
        outcome: ExposureOutcome.incorrect,
      );

      final ranked = VocabularyExposurePolicy.rankWords(
        words: words,
        activityType: ExposureActivityType.wordPronunciation,
        seedKey: 'fixed_seed',
        preferredDifficulty: WordDifficulty.beginner,
        exposureRecords: records,
        now: baseNow,
      );

      // 1. Fresh unseen word ALWAYS comes first.
      expect(ranked[0].id, unseenWord.id);
      // 2. Missed word past revision cooldown returns ahead of recent items.
      expect(ranked[1].id, incorrectDueWord.id);
      // 3. Both recent correct and just-missed words stay deferred behind them.
      final tailIds = ranked.sublist(2).map((w) => w.id).toSet();
      expect(tailIds, {correctRecentWord.id, incorrectImmediateWord.id});
    });

    test('persists outcome across repository restart and never marks unanswered as correct', () async {
      final prefs = FakePreferencesService();
      final repo1 = LocalVocabularyExposureRepository(
        preferencesService: prefs,
      );

      await repo1.recordExposures(
        itemIds: ['word_005'],
        activityType: ExposureActivityType.wordPronunciation,
        now: baseNow,
        sessionId: 's1',
      );
      await repo1.recordExposures(
        itemIds: ['word_005'],
        activityType: ExposureActivityType.wordPronunciation,
        now: baseNow,
        sessionId: 's1',
        markCompleted: true,
        outcome: ExposureOutcome.served,
      );
      await repo1.recordExposures(
        itemIds: ['word_009'],
        activityType: ExposureActivityType.wordPronunciation,
        now: baseNow,
        sessionId: 's2',
        markCompleted: true,
        outcome: ExposureOutcome.incorrect,
      );
      await repo1.recordExposures(
        itemIds: ['word_012'],
        activityType: ExposureActivityType.wordPronunciation,
        now: baseNow,
        sessionId: 's3',
        markCompleted: true,
        outcome: ExposureOutcome.correct,
      );

      // Simulate app restart with a fresh repository instance.
      final repo2 = LocalVocabularyExposureRepository(
        preferencesService: prefs,
      );
      final restored = repo2.readRecordsSync();
      expect(
        restored[VocabularyExposureRecord.keyFor(
              'word_005',
              ExposureActivityType.wordPronunciation,
            )]!
            .lastOutcome,
        ExposureOutcome.served,
      );
      expect(
        restored[VocabularyExposureRecord.keyFor(
              'word_009',
              ExposureActivityType.wordPronunciation,
            )]!
            .lastOutcome,
        ExposureOutcome.incorrect,
      );
      expect(
        restored[VocabularyExposureRecord.keyFor(
              'word_012',
              ExposureActivityType.wordPronunciation,
            )]!
            .lastOutcome,
        ExposureOutcome.correct,
      );
    });

    test('consecutive sessions on the same day rotate without duplicates and track single taps', () async {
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

      final ctrl = container.read(speakingSessionProvider.notifier);

      // Session 1
      await ctrl.startSession(
        type: SpeakingExerciseType.wordPronunciation,
        words: kStarterVocabularyWords,
        preferredLevel: LearningLevel.beginner,
        maxCount: 5,
      );
      final firstIds = container
          .read(speakingSessionProvider)
          .exercises
          .map((e) => e.wordId)
          .toList();
      expect(firstIds.toSet().length, 5);

      // Session 2 on same day immediately rotates away from session 1.
      await ctrl.startSession(
        type: SpeakingExerciseType.wordPronunciation,
        words: kStarterVocabularyWords,
        preferredLevel: LearningLevel.beginner,
        maxCount: 5,
      );
      final secondIds = container
          .read(speakingSessionProvider)
          .exercises
          .map((e) => e.wordId)
          .toList();
      expect(secondIds.toSet().length, 5);
      expect(secondIds.toSet().intersection(firstIds.toSet()), isEmpty);

      // Single-tapped exercise also records exposure.
      final single = kDailyConversationExercises.first;
      await ctrl.startSingleExercise(single);
      final exposure = container.read(vocabularyExposureProvider);
      expect(
        exposure.containsKey(
          VocabularyExposureRecord.keyFor(
            single.id,
            ExposureActivityType.conversation,
          ),
        ),
        isTrue,
      );
    });

    test(
      'handles tiny dataset fallback cleanly without duplicates or crashes',
      () {
        final singleWord = [kStarterVocabularyWords.first];
        final exercises = generator.generateWordExercises(
          words: singleWord,
          preferredLevel: LearningLevel.beginner,
          seedKey: 'tiny',
          maxCount: 5,
        );
        expect(exercises.length, 1);
        expect(exercises.first.wordId, singleWord.first.id);
      },
    );
  });
}
