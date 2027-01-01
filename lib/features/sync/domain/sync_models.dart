import '../../onboarding/domain/placement_assessment.dart';
import '../../practice/domain/achievements_and_weekly.dart';
import '../../practice/domain/learning_streak_and_challenge.dart';
import '../../practice/domain/quiz_models.dart';
import '../../practice/domain/review_record.dart';
import '../../practice/domain/vocabulary_exposure.dart';
import '../../speaking/domain/speaking_models.dart';

/// Ordered logical entity groups migrated from local guest storage to
/// Firestore. Used for checkpointing and safe resume after interruption.
enum MigrationEntityGroup {
  preferences('preferences'),
  dailySessions('daily_sessions'),
  reviewRecords('review_records'),
  quizAttempts('quiz_attempts'),
  speakingAttempts('speaking_attempts'),
  exposure('exposure'),
  streak('streak'),
  thirtyDayChallenge('thirty_day_challenge'),
  weeklyChallenge('weekly_challenge'),
  achievements('achievements'),
  placementAssessment('placement_assessment');

  const MigrationEntityGroup(this.key);

  final String key;

  static MigrationEntityGroup? tryFromKey(Object? raw) {
    if (raw is! String) return null;
    for (final value in MigrationEntityGroup.values) {
      if (value.key == raw) return value;
    }
    return null;
  }
}

/// High-level lifecycle status of guest-to-account cloud migration.
enum MigrationStatus {
  idle('idle'),
  inProgress('in_progress'),
  completed('completed'),
  failed('failed');

  const MigrationStatus(this.key);

  final String key;

  static MigrationStatus fromKey(Object? raw) {
    if (raw is String) {
      for (final value in MigrationStatus.values) {
        if (value.key == raw) return value;
      }
    }
    return MigrationStatus.idle;
  }
}

/// Persisted checkpoint enabling idempotent, resumable migration across
/// restarts or transient network failures.
class MigrationCheckpoint {
  MigrationCheckpoint({
    required this.version,
    required this.targetUid,
    required this.status,
    Set<MigrationEntityGroup> completedGroups = const {},
    Map<String, int> uploadedCounts = const {},
    this.lastError,
    this.updatedAt,
    this.completedAt,
  }) : completedGroups = Set<MigrationEntityGroup>.unmodifiable(
         completedGroups,
       ),
       uploadedCounts = Map<String, int>.unmodifiable(uploadedCounts);

  static const int currentVersion = 1;

  static final MigrationCheckpoint empty = MigrationCheckpoint(
    version: currentVersion,
    targetUid: '',
    status: MigrationStatus.idle,
  );

  final int version;
  final String targetUid;
  final MigrationStatus status;
  final Set<MigrationEntityGroup> completedGroups;
  final Map<String, int> uploadedCounts;
  final String? lastError;
  final DateTime? updatedAt;
  final DateTime? completedAt;

  bool isGroupComplete(MigrationEntityGroup group) =>
      completedGroups.contains(group);

  MigrationCheckpoint copyWith({
    String? targetUid,
    MigrationStatus? status,
    Set<MigrationEntityGroup>? completedGroups,
    Map<String, int>? uploadedCounts,
    String? lastError,
    bool clearError = false,
    DateTime? updatedAt,
    DateTime? completedAt,
    bool clearCompletedAt = false,
  }) {
    return MigrationCheckpoint(
      version: version,
      targetUid: targetUid ?? this.targetUid,
      status: status ?? this.status,
      completedGroups: completedGroups ?? this.completedGroups,
      uploadedCounts: uploadedCounts ?? this.uploadedCounts,
      lastError: clearError ? null : (lastError ?? this.lastError),
      updatedAt: updatedAt ?? this.updatedAt,
      completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
    );
  }

  Map<String, Object?> toMap() => {
    'version': version,
    'targetUid': targetUid,
    'status': status.key,
    'completedGroups': completedGroups.map((g) => g.key).toList()..sort(),
    'uploadedCounts': uploadedCounts,
    'lastError': lastError,
    'updatedAt': updatedAt?.toUtc().toIso8601String(),
    'completedAt': completedAt?.toUtc().toIso8601String(),
  };

  static MigrationCheckpoint? tryFromMap(Object? raw) {
    if (raw is! Map) return null;

    final rawVersion = raw['version'];
    final version = rawVersion is int && rawVersion > 0
        ? rawVersion
        : currentVersion;

    final rawUid = raw['targetUid'];
    if (rawUid is! String) return null;

    final status = MigrationStatus.fromKey(raw['status']);

    final completed = <MigrationEntityGroup>{};
    final rawGroups = raw['completedGroups'];
    if (rawGroups is List) {
      for (final item in rawGroups) {
        final group = MigrationEntityGroup.tryFromKey(item);
        if (group != null) completed.add(group);
      }
    }

    final counts = <String, int>{};
    final rawCounts = raw['uploadedCounts'];
    if (rawCounts is Map) {
      for (final entry in rawCounts.entries) {
        if (entry.key is String && entry.value is int && entry.value >= 0) {
          counts[entry.key as String] = entry.value as int;
        }
      }
    }

    final rawUpdated = raw['updatedAt'];
    final updatedAt = rawUpdated is String
        ? DateTime.tryParse(rawUpdated)
        : null;

    final rawCompleted = raw['completedAt'];
    final completedAt = rawCompleted is String
        ? DateTime.tryParse(rawCompleted)
        : null;

    final rawError = raw['lastError'];
    final lastError = rawError is String && rawError.trim().isNotEmpty
        ? rawError.trim()
        : null;

    return MigrationCheckpoint(
      version: version,
      targetUid: rawUid.trim(),
      status: status,
      completedGroups: completed,
      uploadedCounts: counts,
      lastError: lastError,
      updatedAt: updatedAt,
      completedAt: completedAt,
    );
  }
}

/// Synced learner preferences including learning level, accent, voice, and
/// meaning language.
class SyncedPreferences {
  const SyncedPreferences({
    this.hasCompletedOnboarding = false,
    this.displayName = '',
    this.learningFocusKey = 'everyday',
    this.learningLevelKey,
    this.preferredAccentLocale,
    this.preferredTtsVoiceName,
    this.preferredTtsVoiceLocale,
    this.preferredMeaningLanguage,
    this.updatedAt,
  });

  final bool hasCompletedOnboarding;
  final String displayName;
  final String learningFocusKey;
  final String? learningLevelKey;
  final String? preferredAccentLocale;
  final String? preferredTtsVoiceName;
  final String? preferredTtsVoiceLocale;
  final String? preferredMeaningLanguage;
  final DateTime? updatedAt;

  Map<String, Object?> toMap() => {
    'hasCompletedOnboarding': hasCompletedOnboarding,
    'displayName': displayName,
    'learningFocusKey': learningFocusKey,
    'learningLevelKey': learningLevelKey,
    'preferredAccentLocale': preferredAccentLocale,
    'preferredTtsVoiceName': preferredTtsVoiceName,
    'preferredTtsVoiceLocale': preferredTtsVoiceLocale,
    'preferredMeaningLanguage': preferredMeaningLanguage,
    'updatedAt': updatedAt?.toUtc().toIso8601String(),
  };

  static SyncedPreferences? tryFromMap(Object? raw) {
    if (raw is! Map) return null;

    final rawUpdated = raw['updatedAt'];
    return SyncedPreferences(
      hasCompletedOnboarding: raw['hasCompletedOnboarding'] == true,
      displayName: raw['displayName'] is String
          ? (raw['displayName'] as String).trim()
          : '',
      learningFocusKey:
          raw['learningFocusKey'] is String &&
              (raw['learningFocusKey'] as String).trim().isNotEmpty
          ? (raw['learningFocusKey'] as String).trim()
          : 'everyday',
      learningLevelKey: _optString(raw['learningLevelKey']),
      preferredAccentLocale: _optString(raw['preferredAccentLocale']),
      preferredTtsVoiceName: _optString(raw['preferredTtsVoiceName']),
      preferredTtsVoiceLocale: _optString(raw['preferredTtsVoiceLocale']),
      preferredMeaningLanguage: _optString(raw['preferredMeaningLanguage']),
      updatedAt: rawUpdated is String ? DateTime.tryParse(rawUpdated) : null,
    );
  }

  static String? _optString(Object? raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

/// Persisted daily vocabulary session payload for one local calendar date.
class DailySessionSnapshot {
  DailySessionSnapshot({
    required this.dateKey,
    List<String> wordIds = const [],
    List<String> completedWordIds = const [],
  }) : wordIds = List<String>.unmodifiable(wordIds),
       completedWordIds = List<String>.unmodifiable(completedWordIds);

  final String dateKey;
  final List<String> wordIds;
  final List<String> completedWordIds;

  Map<String, Object?> toMap() => {
    'dateKey': dateKey,
    'wordIds': wordIds,
    'completedWordIds': completedWordIds,
  };

  static DailySessionSnapshot? tryFromMap(Object? raw) {
    if (raw is! Map) return null;
    final rawDate = raw['dateKey'];
    if (rawDate is! String || rawDate.trim().isEmpty) return null;
    return DailySessionSnapshot(
      dateKey: rawDate.trim(),
      wordIds: _stringList(raw['wordIds']),
      completedWordIds: _stringList(raw['completedWordIds']),
    );
  }

  static List<String> _stringList(Object? raw) {
    if (raw is! List) return const [];
    final out = <String>[];
    final seen = <String>{};
    for (final item in raw) {
      if (item is String && item.trim().isNotEmpty && seen.add(item.trim())) {
        out.add(item.trim());
      }
    }
    return out;
  }
}

/// Complete typed snapshot of all local or cloud learner progress.
class UserSyncSnapshot {
  UserSyncSnapshot({
    required this.preferences,
    Map<String, DailySessionSnapshot> dailySessions = const {},
    Map<String, ReviewRecord> reviewRecords = const {},
    List<QuizAttempt> quizAttempts = const [],
    List<SpeakingAttempt> speakingAttempts = const [],
    Map<String, VocabularyExposureRecord> exposureRecords = const {},
    LearningStreakState? streak,
    ThirtyDayChallengeState? thirtyDayChallenge,
    this.weeklyChallenge,
    Map<String, UnlockedAchievement> achievements = const {},
    this.placementAssessment,
  }) : dailySessions = Map<String, DailySessionSnapshot>.unmodifiable(
         dailySessions,
       ),
       reviewRecords = Map<String, ReviewRecord>.unmodifiable(reviewRecords),
       quizAttempts = List<QuizAttempt>.unmodifiable(quizAttempts),
       speakingAttempts = List<SpeakingAttempt>.unmodifiable(speakingAttempts),
       exposureRecords = Map<String, VocabularyExposureRecord>.unmodifiable(
         exposureRecords,
       ),
       streak = streak ?? LearningStreakState.empty,
       thirtyDayChallenge = thirtyDayChallenge ?? ThirtyDayChallengeState.empty,
       achievements = Map<String, UnlockedAchievement>.unmodifiable(
         achievements,
       );

  final SyncedPreferences preferences;
  final Map<String, DailySessionSnapshot> dailySessions;
  final Map<String, ReviewRecord> reviewRecords;
  final List<QuizAttempt> quizAttempts;
  final List<SpeakingAttempt> speakingAttempts;
  final Map<String, VocabularyExposureRecord> exposureRecords;
  final LearningStreakState streak;
  final ThirtyDayChallengeState thirtyDayChallenge;
  final WeeklyChallengeState? weeklyChallenge;
  final Map<String, UnlockedAchievement> achievements;
  final PlacementAssessmentRecord? placementAssessment;
}

/// Single document write operation executed in chunked Firestore batches.
class SyncDocumentWrite {
  const SyncDocumentWrite({
    required this.relativePath,
    required this.data,
    this.merge = true,
  });

  /// Document path relative to `users/{uid}/` (e.g. `wordProgress/word_001`).
  final String relativePath;
  final Map<String, Object?> data;
  final bool merge;
}

/// Abstraction for cloud learning-data storage backed by Firestore Spark.
abstract interface class CloudSyncRepository {
  Future<UserSyncSnapshot> fetchRemoteSnapshot(String uid);

  Future<void> writeBatch(String uid, List<SyncDocumentWrite> writes);

  Future<void> saveRemoteCheckpoint(String uid, MigrationCheckpoint checkpoint);

  Future<MigrationCheckpoint?> fetchRemoteCheckpoint(String uid);
}
