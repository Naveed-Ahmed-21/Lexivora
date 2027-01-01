import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/errors/app_failure.dart';
import '../../onboarding/domain/placement_assessment.dart';
import '../../practice/domain/achievements_and_weekly.dart';
import '../../practice/domain/learning_streak_and_challenge.dart';
import '../../practice/domain/quiz_models.dart';
import '../../practice/domain/review_record.dart';
import '../../practice/domain/vocabulary_exposure.dart';
import '../../speaking/domain/speaking_models.dart';
import '../domain/sync_models.dart';

/// Cloud Firestore Spark implementation of [CloudSyncRepository].
///
/// Uses strict owner-scoped paths under `users/{uid}/...` and chunked batches
/// (`<= 400` writes per batch) to stay safely under Firestore's 500-write limit.
class FirestoreSyncRepository implements CloudSyncRepository {
  FirestoreSyncRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  static const int maxBatchSize = 400;

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, Object?>> _userDoc(String uid) =>
      _firestore.collection('users').doc(uid);

  @override
  Future<UserSyncSnapshot> fetchRemoteSnapshot(String uid) async {
    try {
      final userRef = _userDoc(uid);

      final prefsSnap = await userRef
          .collection('preferences')
          .doc('current')
          .get();
      final preferences =
          SyncedPreferences.tryFromMap(prefsSnap.data()) ??
          const SyncedPreferences();

      final dailySnap = await userRef.collection('dailySessions').get();
      final dailySessions = <String, DailySessionSnapshot>{};
      for (final doc in dailySnap.docs) {
        final parsed = DailySessionSnapshot.tryFromMap({
          ...doc.data(),
          'dateKey': doc.id,
        });
        if (parsed != null) dailySessions[parsed.dateKey] = parsed;
      }

      final reviewSnap = await userRef.collection('wordProgress').get();
      final reviewRecords = <String, ReviewRecord>{};
      for (final doc in reviewSnap.docs) {
        final parsed = ReviewRecord.tryFromMap(doc.data());
        if (parsed != null) reviewRecords[parsed.wordId] = parsed;
      }

      final quizSnap = await userRef.collection('quizAttempts').get();
      final quizAttempts = <QuizAttempt>[];
      for (final doc in quizSnap.docs) {
        final parsed = QuizAttempt.tryFromMap(doc.data());
        if (parsed != null) quizAttempts.add(parsed);
      }

      final speakingSnap = await userRef.collection('speakingAttempts').get();
      final speakingAttempts = <SpeakingAttempt>[];
      for (final doc in speakingSnap.docs) {
        final parsed = SpeakingAttempt.tryFromMap(doc.data());
        if (parsed != null) speakingAttempts.add(parsed);
      }

      final exposureSnap = await userRef.collection('exposure').get();
      final exposureRecords = <String, VocabularyExposureRecord>{};
      for (final doc in exposureSnap.docs) {
        final parsed = VocabularyExposureRecord.tryFromMap(doc.data());
        if (parsed != null) exposureRecords[parsed.compositeKey] = parsed;
      }

      final streakSnap = await userRef
          .collection('streak')
          .doc('current')
          .get();
      final streak =
          LearningStreakState.tryFromMap(streakSnap.data()) ??
          LearningStreakState.empty;

      final thirtyDaySnap = await userRef
          .collection('challengeProgress')
          .doc('thirty_day')
          .get();
      final thirtyDay =
          ThirtyDayChallengeState.tryFromMap(thirtyDaySnap.data()) ??
          ThirtyDayChallengeState.empty;

      final weeklySnap = await userRef
          .collection('challengeProgress')
          .doc('weekly')
          .get();
      final weekly = WeeklyChallengeState.tryFromMap(weeklySnap.data());

      final achSnap = await userRef.collection('achievements').get();
      final achievements = <String, UnlockedAchievement>{};
      for (final doc in achSnap.docs) {
        final parsed = UnlockedAchievement.tryFromMap(doc.data());
        if (parsed != null) achievements[parsed.achievementId] = parsed;
      }

      final placementSnap = await userRef
          .collection('placementAssessments')
          .doc('latest')
          .get();
      final placement = PlacementAssessmentRecord.tryFromMap(
        placementSnap.data(),
      );

      return UserSyncSnapshot(
        preferences: preferences,
        dailySessions: dailySessions,
        reviewRecords: reviewRecords,
        quizAttempts: quizAttempts,
        speakingAttempts: speakingAttempts,
        exposureRecords: exposureRecords,
        streak: streak,
        thirtyDayChallenge: thirtyDay,
        weeklyChallenge: weekly,
        achievements: achievements,
        placementAssessment: placement,
      );
    } on FirebaseException catch (error) {
      throw NetworkFailure(_mapFirestoreError(error));
    } catch (_) {
      throw const NetworkFailure(
        'Could not load cloud progress. Your local guest data is safe.',
      );
    }
  }

  @override
  Future<void> writeBatch(String uid, List<SyncDocumentWrite> writes) async {
    if (writes.isEmpty) return;

    try {
      final userPath = 'users/$uid';
      for (var i = 0; i < writes.length; i += maxBatchSize) {
        final end = (i + maxBatchSize < writes.length)
            ? i + maxBatchSize
            : writes.length;
        final chunk = writes.sublist(i, end);
        final batch = _firestore.batch();

        for (final write in chunk) {
          final docRef = _firestore.doc('$userPath/${write.relativePath}');
          batch.set(docRef, write.data, SetOptions(merge: write.merge));
        }
        await batch.commit();
      }
    } on FirebaseException catch (error) {
      throw NetworkFailure(_mapFirestoreError(error));
    } catch (_) {
      throw const NetworkFailure(
        'Cloud upload paused due to a connection error. Your local progress '
        'remains safe.',
      );
    }
  }

  @override
  Future<void> saveRemoteCheckpoint(
    String uid,
    MigrationCheckpoint checkpoint,
  ) async {
    try {
      await _userDoc(uid).set({
        'migrationState': checkpoint.toMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } on FirebaseException catch (error) {
      throw NetworkFailure(_mapFirestoreError(error));
    }
  }

  @override
  Future<MigrationCheckpoint?> fetchRemoteCheckpoint(String uid) async {
    try {
      final snap = await _userDoc(uid).get();
      final data = snap.data();
      if (data == null) return null;
      return MigrationCheckpoint.tryFromMap(data['migrationState']);
    } on FirebaseException catch (error) {
      throw NetworkFailure(_mapFirestoreError(error));
    }
  }

  String _mapFirestoreError(FirebaseException error) {
    return switch (error.code) {
      'permission-denied' =>
        'Access denied by cloud security rules. Sign in with the owning '
            'account and try again.',
      'unavailable' || 'deadline-exceeded' =>
        'Cloud sync is temporarily unavailable or offline. Your local data is '
            'safe.',
      'resource-exhausted' =>
        'Cloud quota reached for now. Your local learning data is unaffected.',
      _ => 'Cloud sync could not finish right now. Please try again later.',
    };
  }
}

/// Safe fallback used when Firebase configuration files are missing.
class UnconfiguredCloudSyncRepository implements CloudSyncRepository {
  const UnconfiguredCloudSyncRepository();

  @override
  Future<MigrationCheckpoint?> fetchRemoteCheckpoint(String uid) async => null;

  @override
  Future<UserSyncSnapshot> fetchRemoteSnapshot(String uid) async {
    throw const NetworkFailure(
      'Cloud sync is not configured yet. All progress stays on this device.',
    );
  }

  @override
  Future<void> saveRemoteCheckpoint(
    String uid,
    MigrationCheckpoint checkpoint,
  ) async {
    throw const NetworkFailure(
      'Cloud sync is not configured yet. All progress stays on this device.',
    );
  }

  @override
  Future<void> writeBatch(String uid, List<SyncDocumentWrite> writes) async {
    throw const NetworkFailure(
      'Cloud sync is not configured yet. All progress stays on this device.',
    );
  }
}
