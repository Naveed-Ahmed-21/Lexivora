import 'dart:convert';

import '../../../core/services/preferences_service.dart';
import '../../onboarding/data/local_placement_repository.dart';
import '../../practice/data/local_achievement_repository.dart';
import '../../practice/data/local_practice_repository.dart';
import '../../practice/data/local_quiz_attempt_repository.dart';
import '../../practice/data/local_streak_challenge_repository.dart';
import '../../practice/data/local_vocabulary_exposure_repository.dart';
import '../../speaking/data/local_speaking_repository.dart';
import '../domain/sync_models.dart';

/// Reads and writes complete local learner snapshots without ever deleting
/// guest data during migration or sync failures.
class LocalSnapshotCollector {
  LocalSnapshotCollector({required PreferencesService preferencesService})
    : _preferences = preferencesService,
      _practiceRepository = LocalPracticeRepository(
        preferencesService: preferencesService,
      ),
      _quizAttemptRepository = LocalQuizAttemptRepository(
        preferencesService: preferencesService,
      ),
      _speakingRepository = LocalSpeakingRepository(
        preferencesService: preferencesService,
      ),
      _exposureRepository = LocalVocabularyExposureRepository(
        preferencesService: preferencesService,
      ),
      _streakChallengeRepository = LocalStreakChallengeRepository(
        preferencesService: preferencesService,
      ),
      _achievementRepository = LocalAchievementRepository(
        preferencesService: preferencesService,
      ),
      _placementRepository = LocalPlacementAssessmentRepository(
        preferencesService: preferencesService,
      );

  final PreferencesService _preferences;
  final LocalPracticeRepository _practiceRepository;
  final LocalQuizAttemptRepository _quizAttemptRepository;
  final LocalSpeakingRepository _speakingRepository;
  final LocalVocabularyExposureRepository _exposureRepository;
  final LocalStreakChallengeRepository _streakChallengeRepository;
  final LocalAchievementRepository _achievementRepository;
  final LocalPlacementAssessmentRepository _placementRepository;

  Future<UserSyncSnapshot> collect() async {
    final updatedIso = _preferences.getPreferencesUpdatedAtIso();
    final preferences = SyncedPreferences(
      hasCompletedOnboarding: _preferences.hasCompletedOnboarding,
      displayName: _preferences.displayName,
      learningFocusKey: _preferences.learningFocusKey,
      learningLevelKey: _preferences.learningLevelKey,
      preferredAccentLocale: _preferences.preferredAccentLocale,
      preferredTtsVoiceName: _preferences.preferredTtsVoiceName,
      preferredTtsVoiceLocale: _preferences.preferredTtsVoiceLocale,
      preferredMeaningLanguage: _preferences.getMeaningLanguageCode(),
      updatedAt: updatedIso == null ? null : DateTime.tryParse(updatedIso),
    );

    final dailySessions = <String, DailySessionSnapshot>{};
    for (final dateKey in _preferences.getAllDailyDateKeys()) {
      dailySessions[dateKey] = DailySessionSnapshot(
        dateKey: dateKey,
        wordIds: _preferences.getDailyWordIds(dateKey),
        completedWordIds: _preferences.getCompletedWordIds(dateKey),
      );
    }

    final reviewRecords = await _practiceRepository.getReviewRecords();
    final quizAttempts = await _quizAttemptRepository.getAttempts();
    final speakingAttempts = await _speakingRepository.getAttempts();
    final exposureRecords = await _exposureRepository.getRecords();
    final streak = _streakChallengeRepository.readStreakSync();
    final thirtyDay = _streakChallengeRepository.readChallengeSync();
    final weekly = _achievementRepository.readWeeklyChallengeSync();
    final achievements = _achievementRepository.readUnlockedSync();
    final placement = _placementRepository.readRecordSync();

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
  }

  /// Safely persists a merged snapshot back to local storage.
  Future<void> applyMergedLocally(UserSyncSnapshot merged) async {
    final prefs = merged.preferences;
    if (prefs.hasCompletedOnboarding) {
      await _preferences.saveOnboarding(
        displayName: prefs.displayName,
        learningFocusKey: prefs.learningFocusKey,
      );
    }
    if (prefs.learningLevelKey != null) {
      await _preferences.saveLearningLevelKey(prefs.learningLevelKey!);
    }
    if (prefs.preferredAccentLocale != null) {
      await _preferences.savePreferredAccentLocale(prefs.preferredAccentLocale);
    }
    if (prefs.preferredTtsVoiceName != null) {
      await _preferences.savePreferredTtsVoiceName(prefs.preferredTtsVoiceName);
    }
    if (prefs.preferredTtsVoiceLocale != null) {
      await _preferences.savePreferredTtsVoiceLocale(
        prefs.preferredTtsVoiceLocale,
      );
    }
    if (prefs.preferredMeaningLanguage != null) {
      await _preferences.saveMeaningLanguageCode(
        prefs.preferredMeaningLanguage!,
      );
    }
    if (prefs.updatedAt != null) {
      await _preferences.savePreferencesUpdatedAtIso(
        prefs.updatedAt!.toUtc().toIso8601String(),
      );
    }

    for (final session in merged.dailySessions.values) {
      if (session.wordIds.isNotEmpty) {
        await _preferences.saveDailyWordIds(session.dateKey, session.wordIds);
      }
      if (session.completedWordIds.isNotEmpty) {
        await _preferences.saveCompletedWordIds(
          session.dateKey,
          session.completedWordIds,
        );
      }
    }

    if (merged.reviewRecords.isNotEmpty) {
      await _preferences.saveReviewRecordsJson(
        jsonEncode({
          for (final entry in merged.reviewRecords.entries)
            entry.key: entry.value.toMap(),
        }),
      );
    }

    if (merged.quizAttempts.isNotEmpty) {
      await _preferences.savePracticeAttemptsJson(
        jsonEncode(merged.quizAttempts.map((a) => a.toMap()).toList()),
      );
    }

    if (merged.speakingAttempts.isNotEmpty) {
      await _preferences.saveSpeakingAttemptsJson(
        jsonEncode(merged.speakingAttempts.map((a) => a.toMap()).toList()),
      );
    }

    if (merged.exposureRecords.isNotEmpty) {
      await _preferences.saveVocabularyExposureJson(
        jsonEncode(
          merged.exposureRecords.values.map((r) => r.toMap()).toList(),
        ),
      );
    }

    if (merged.streak.qualifyingDateKeys.isNotEmpty ||
        merged.streak.bestStreak > 0) {
      await _preferences.saveLearningStreakJson(
        jsonEncode(merged.streak.toMap()),
      );
    }

    if (merged.thirtyDayChallenge.completedDays.isNotEmpty ||
        merged.thirtyDayChallenge.startedDateKey != null) {
      await _preferences.saveThirtyDayChallengeJson(
        jsonEncode(merged.thirtyDayChallenge.toMap()),
      );
    }

    if (merged.weeklyChallenge != null) {
      await _preferences.saveWeeklyChallengeJson(
        jsonEncode(merged.weeklyChallenge!.toMap()),
      );
    }

    if (merged.achievements.isNotEmpty) {
      await _preferences.saveAchievementsJson(
        jsonEncode(merged.achievements.values.map((a) => a.toMap()).toList()),
      );
    }

    if (merged.placementAssessment != null) {
      await _preferences.savePlacementAssessmentJson(
        jsonEncode(merged.placementAssessment!.toMap()),
      );
    }
  }

  MigrationCheckpoint readCheckpoint() {
    final raw = _preferences.getMigrationCheckpointJson();
    if (raw == null || raw.trim().isEmpty) return MigrationCheckpoint.empty;
    try {
      final decoded = jsonDecode(raw);
      return MigrationCheckpoint.tryFromMap(decoded) ??
          MigrationCheckpoint.empty;
    } on FormatException {
      return MigrationCheckpoint.empty;
    }
  }

  Future<void> saveCheckpoint(MigrationCheckpoint checkpoint) async {
    await _preferences.saveMigrationCheckpointJson(
      jsonEncode(checkpoint.toMap()),
    );
  }
}
