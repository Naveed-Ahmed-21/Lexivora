import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/features/onboarding/domain/placement_assessment.dart';
import 'package:lexivora/features/practice/domain/achievements_and_weekly.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/features/practice/domain/learning_streak_and_challenge.dart';
import 'package:lexivora/features/practice/domain/quiz_models.dart';
import 'package:lexivora/features/practice/domain/review_record.dart';
import 'package:lexivora/features/practice/domain/vocabulary_exposure.dart';
import 'package:lexivora/features/speaking/domain/speaking_models.dart';
import 'package:lexivora/features/sync/application/guest_migration_service.dart';
import 'package:lexivora/features/sync/data/local_snapshot_collector.dart';
import 'package:lexivora/features/sync/domain/sync_conflict_resolver.dart';
import 'package:lexivora/features/sync/domain/sync_models.dart';

import '../../fakes/fake_services.dart';

class _FakeCloudSyncRepository implements CloudSyncRepository {
  UserSyncSnapshot remote = UserSyncSnapshot(
    preferences: const SyncedPreferences(),
  );
  MigrationCheckpoint? savedCheckpoint;
  final Map<String, Map<String, Object?>> storedDocs = {};
  final Set<String> failPathsContaining = {};
  int writeBatchCalls = 0;

  @override
  Future<UserSyncSnapshot> fetchRemoteSnapshot(String uid) async => remote;

  @override
  Future<void> writeBatch(String uid, List<SyncDocumentWrite> writes) async {
    writeBatchCalls++;
    for (final write in writes) {
      for (final token in failPathsContaining) {
        if (write.relativePath.contains(token)) {
          throw const NetworkFailure('Simulated offline failure');
        }
      }
    }
    for (final write in writes) {
      storedDocs['users/$uid/${write.relativePath}'] =
          Map<String, Object?>.from(write.data);
    }
  }

  @override
  Future<void> saveRemoteCheckpoint(
    String uid,
    MigrationCheckpoint checkpoint,
  ) async {
    savedCheckpoint = checkpoint;
  }

  @override
  Future<MigrationCheckpoint?> fetchRemoteCheckpoint(String uid) async =>
      savedCheckpoint;
}

QuizAttempt _quiz(String id, DateTime completedAt) {
  return QuizAttempt(
    attemptId: id,
    quizId: 'quiz_$id',
    completedAt: completedAt,
    score: 1,
    totalQuestions: 1,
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
        explanation: 'Express clearly.',
      ),
    ],
  );
}

SpeakingAttempt _speaking(String id, DateTime ts) {
  return SpeakingAttempt(
    attemptId: id,
    exerciseId: 'ex_$id',
    exerciseType: SpeakingExerciseType.wordPronunciation,
    learningLevel: LearningLevel.intermediate,
    expectedText: 'articulate',
    recognizedText: 'articulate',
    timestamp: ts,
    transcriptionMatched: true,
    completed: true,
    wordId: 'word_001',
  );
}

void main() {
  group('SyncConflictResolver', () {
    test('prefers newer preferences while preserving unset values', () {
      final merged = SyncConflictResolver.mergePreferences(
        SyncedPreferences(
          hasCompletedOnboarding: true,
          displayName: 'Naveed',
          learningLevelKey: 'beginner',
          preferredAccentLocale: null,
          updatedAt: DateTime.utc(2026, 12, 20),
        ),
        SyncedPreferences(
          hasCompletedOnboarding: false,
          displayName: 'Old Name',
          learningLevelKey: 'advanced',
          preferredAccentLocale: 'en-IN',
          updatedAt: DateTime.utc(2026, 12, 25),
        ),
      );

      expect(merged.hasCompletedOnboarding, isTrue);
      expect(merged.learningLevelKey, 'advanced');
      expect(merged.preferredAccentLocale, 'en-IN');
      expect(merged.displayName, 'Old Name');
    });

    test(
      'unions daily sessions, attempts, streaks, challenges, achievements',
      () {
        final t1 = DateTime.utc(2026, 12, 20, 10);
        final t2 = DateTime.utc(2026, 12, 22, 10);

        final local = UserSyncSnapshot(
          preferences: const SyncedPreferences(),
          dailySessions: {
            '2026-12-20': DailySessionSnapshot(
              dateKey: '2026-12-20',
              wordIds: const ['word_001', 'word_002'],
              completedWordIds: const ['word_001'],
            ),
          },
          reviewRecords: {
            'word_001': ReviewRecord(
              wordId: 'word_001',
              timesReviewed: 3,
              repetitions: 2,
              lastReviewedAt: t2,
            ),
          },
          quizAttempts: [_quiz('qa_1', t1), _quiz('qa_shared', t1)],
          speakingAttempts: [_speaking('sa_1', t1)],
          exposureRecords: {
            'mcq::word_001': VocabularyExposureRecord(
              itemId: 'word_001',
              activityType: ExposureActivityType.mcq,
              lastExposedAt: t2,
              recentExposureCount: 2,
              lastOutcome: ExposureOutcome.correct,
            ),
          },
          streak: LearningStreakState(
            currentStreak: 2,
            bestStreak: 2,
            lastQualifyingDateKey: '2026-12-21',
            qualifyingDateKeys: {'2026-12-20', '2026-12-21'},
          ),
          thirtyDayChallenge: ThirtyDayChallengeState(
            startedDateKey: '2026-12-20',
            completedDays: const [
              ChallengeDayRecord(dayNumber: 1, completedDateKey: '2026-12-20'),
            ],
          ),
          achievements: {
            'streak_1': UnlockedAchievement(
              achievementId: 'streak_1',
              unlockedAt: t2,
            ),
          },
          placementAssessment: PlacementAssessmentRecord(
            submissionId: 'pa_1',
            completedAt: t1,
            vocabularyScore: 4,
            vocabularyTotal: 9,
            recommendedLevel: LearningLevel.beginner,
            confirmedLevel: LearningLevel.beginner,
            speakingStatus: SpeakingCheckStatus.skipped,
            dailyWordTarget: 10,
            dailyCommitmentMinutes: 10,
          ),
        );

        final remote = UserSyncSnapshot(
          preferences: const SyncedPreferences(),
          dailySessions: {
            '2026-12-20': DailySessionSnapshot(
              dateKey: '2026-12-20',
              wordIds: const ['word_001', 'word_003'],
              completedWordIds: const ['word_003'],
            ),
          },
          reviewRecords: {
            'word_001': ReviewRecord(
              wordId: 'word_001',
              timesReviewed: 1,
              repetitions: 1,
              lastReviewedAt: t1,
            ),
          },
          quizAttempts: [_quiz('qa_2', t2), _quiz('qa_shared', t1)],
          speakingAttempts: [_speaking('sa_2', t2)],
          exposureRecords: {
            'mcq::word_001': VocabularyExposureRecord(
              itemId: 'word_001',
              activityType: ExposureActivityType.mcq,
              lastExposedAt: t1,
              recentExposureCount: 5,
              lastOutcome: ExposureOutcome.incorrect,
            ),
          },
          streak: LearningStreakState(
            currentStreak: 1,
            bestStreak: 4,
            lastQualifyingDateKey: '2026-12-22',
            qualifyingDateKeys: {'2026-12-22'},
          ),
          thirtyDayChallenge: ThirtyDayChallengeState(
            startedDateKey: '2026-12-19',
            completedDays: const [
              ChallengeDayRecord(dayNumber: 1, completedDateKey: '2026-12-19'),
              ChallengeDayRecord(dayNumber: 2, completedDateKey: '2026-12-20'),
            ],
          ),
          achievements: {
            'streak_1': UnlockedAchievement(
              achievementId: 'streak_1',
              unlockedAt: t1,
            ),
          },
          placementAssessment: PlacementAssessmentRecord(
            submissionId: 'pa_2',
            completedAt: t2,
            vocabularyScore: 7,
            vocabularyTotal: 9,
            recommendedLevel: LearningLevel.intermediate,
            confirmedLevel: LearningLevel.intermediate,
            speakingStatus: SpeakingCheckStatus.completed,
            dailyWordTarget: 10,
            dailyCommitmentMinutes: 15,
          ),
        );

        final merged = SyncConflictResolver.merge(local: local, remote: remote);

        expect(
          merged.dailySessions['2026-12-20']?.completedWordIds,
          unorderedEquals(['word_001', 'word_003']),
        );
        expect(merged.reviewRecords['word_001']?.timesReviewed, 3);
        expect(
          merged.quizAttempts.map((a) => a.attemptId),
          unorderedEquals(['qa_2', 'qa_1', 'qa_shared']),
        );
        expect(merged.quizAttempts.first.attemptId, 'qa_2');
        expect(merged.speakingAttempts.map((a) => a.attemptId), [
          'sa_2',
          'sa_1',
        ]);
        expect(merged.exposureRecords['mcq::word_001']?.recentExposureCount, 5);
        expect(
          merged.exposureRecords['mcq::word_001']?.lastOutcome,
          ExposureOutcome.correct,
        );
        expect(merged.streak.qualifyingDateKeys.length, 3);
        expect(merged.streak.currentStreak, 3);
        expect(merged.streak.bestStreak, 4);
        expect(merged.thirtyDayChallenge.startedDateKey, '2026-12-19');
        expect(
          merged.thirtyDayChallenge.completedDays
              .map((d) => '${d.dayNumber}:${d.completedDateKey}')
              .toList(),
          ['1:2026-12-19', '2:2026-12-20'],
        );
        expect(merged.achievements['streak_1']?.unlockedAt, t1);
        expect(merged.placementAssessment?.submissionId, 'pa_2');
      },
    );
  });

  group('GuestMigrationService', () {
    test('migrates all local categories idempotently and resumes on retry', () async {
      final prefs = FakePreferencesService(
        hasCompletedOnboarding: true,
        displayName: 'Naveed',
        learningFocusKey: 'career',
        learningLevelKey: 'intermediate',
      );
      await prefs.savePreferredAccentLocale('en-IN');
      await prefs.saveMeaningLanguageCode('ta');
      await prefs.saveDailyWordIds('2026-12-30', const ['word_001']);
      await prefs.saveCompletedWordIds('2026-12-30', const ['word_001']);
      await prefs.saveReviewRecordsJson(
        jsonEncode({
          'word_001': ReviewRecord(
            wordId: 'word_001',
            timesReviewed: 2,
            repetitions: 1,
            lastReviewedAt: DateTime.utc(2026, 12, 30),
          ).toMap(),
        }),
      );
      await prefs.savePracticeAttemptsJson(
        jsonEncode([_quiz('qa_100', DateTime.utc(2026, 12, 30)).toMap()]),
      );
      await prefs.saveSpeakingAttemptsJson(
        jsonEncode([_speaking('sa_100', DateTime.utc(2026, 12, 30)).toMap()]),
      );
      await prefs.saveLearningStreakJson(
        jsonEncode(
          LearningStreakState(
            currentStreak: 1,
            bestStreak: 1,
            lastQualifyingDateKey: '2026-12-30',
            qualifyingDateKeys: {'2026-12-30'},
          ).toMap(),
        ),
      );
      await prefs.saveThirtyDayChallengeJson(
        jsonEncode(
          ThirtyDayChallengeState(
            startedDateKey: '2026-12-30',
            completedDays: const [
              ChallengeDayRecord(dayNumber: 1, completedDateKey: '2026-12-30'),
            ],
          ).toMap(),
        ),
      );
      await prefs.saveAchievementsJson(
        jsonEncode([
          UnlockedAchievement(
            achievementId: 'streak_1',
            unlockedAt: DateTime.utc(2026, 12, 30),
          ).toMap(),
        ]),
      );
      await prefs.savePlacementAssessmentJson(
        jsonEncode(
          PlacementAssessmentRecord(
            submissionId: 'pa_100',
            completedAt: DateTime.utc(2026, 12, 30),
            vocabularyScore: 6,
            vocabularyTotal: 9,
            recommendedLevel: LearningLevel.intermediate,
            confirmedLevel: LearningLevel.intermediate,
            speakingStatus: SpeakingCheckStatus.completed,
            dailyWordTarget: 10,
            dailyCommitmentMinutes: 15,
          ).toMap(),
        ),
      );

      final cloud = _FakeCloudSyncRepository()
        ..failPathsContaining.add('quizAttempts');

      final service = GuestMigrationService(
        localCollector: LocalSnapshotCollector(preferencesService: prefs),
        cloudRepository: cloud,
        clock: () => DateTime.utc(2026, 12, 31),
      );

      // First run fails mid-way at quizAttempts; local data MUST stay intact!
      final failed = await service.migrateForUser(uid: 'user_abc');
      expect(failed.status, MigrationStatus.failed);
      expect(
        failed.completedGroups,
        contains(MigrationEntityGroup.preferences),
      );
      expect(
        failed.completedGroups,
        contains(MigrationEntityGroup.reviewRecords),
      );
      expect(
        failed.completedGroups.contains(MigrationEntityGroup.quizAttempts),
        isFalse,
      );
      expect(prefs.displayName, 'Naveed');
      expect(prefs.getPracticeAttemptsJson(), isNotNull);

      final writesAfterFailure = cloud.writeBatchCalls;

      // Retry resumes from quizAttempts without re-uploading completed groups.
      cloud.failPathsContaining.clear();
      final completed = await service.migrateForUser(uid: 'user_abc');
      expect(completed.status, MigrationStatus.completed);
      expect(
        completed.completedGroups.length,
        MigrationEntityGroup.values.length,
      );
      expect(cloud.writeBatchCalls, greaterThan(writesAfterFailure));
      expect(
        cloud.storedDocs.containsKey('users/user_abc/preferences/current'),
        isTrue,
      );
      expect(
        cloud.storedDocs.containsKey('users/user_abc/dailySessions/2026-12-30'),
        isTrue,
      );
      expect(
        cloud.storedDocs.containsKey('users/user_abc/wordProgress/word_001'),
        isTrue,
      );
      expect(
        cloud.storedDocs.containsKey('users/user_abc/quizAttempts/qa_100'),
        isTrue,
      );
      expect(
        cloud.storedDocs.containsKey('users/user_abc/speakingAttempts/sa_100'),
        isTrue,
      );
      expect(
        cloud.storedDocs.containsKey('users/user_abc/streak/current'),
        isTrue,
      );
      expect(
        cloud.storedDocs.containsKey(
          'users/user_abc/challengeProgress/thirty_day',
        ),
        isTrue,
      );
      expect(
        cloud.storedDocs.containsKey('users/user_abc/achievements/streak_1'),
        isTrue,
      );
      expect(
        cloud.storedDocs.containsKey(
          'users/user_abc/placementAssessments/latest',
        ),
        isTrue,
      );
      // Local guest data is preserved even after completed migration.
      expect(prefs.getCompletedWordIds('2026-12-30'), ['word_001']);
      expect(prefs.preferredAccentLocale, 'en-IN');
      expect(prefs.getMeaningLanguageCode(), 'ta');
    });
  });
}
