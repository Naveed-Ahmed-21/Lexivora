import 'package:shared_preferences/shared_preferences.dart';

/// Abstraction for small, non-sensitive local preferences and daily progress.
abstract interface class PreferencesService {
  /// Stable scope prefix isolating this instance's storage keys.
  String get storageScopeKey;

  /// Returns `true` when this scope contains meaningful recorded learning
  /// progress (reviews, quizzes, speaking attempts, daily completions, streak,
  /// challenge, achievements, or placement).
  bool get hasMeaningfulLearningData;

  bool get hasCompletedOnboarding;
  String get displayName;
  String get learningFocusKey;

  /// Stored learning level key, or `null` if the learner has not explicitly
  /// chosen a level yet.
  String? get learningLevelKey;
  Future<void> saveLearningLevelKey(String levelKey);

  /// Stored English TTS accent locale tag (`en-IN`, `en-GB`, `en-US`), or
  /// `null` if the learner has not chosen an accent preference yet.
  String? get preferredAccentLocale;
  Future<void> savePreferredAccentLocale(String? localeTag);

  /// Stored device TTS voice name selected in Settings, or `null`.
  String? get preferredTtsVoiceName;
  Future<void> savePreferredTtsVoiceName(String? voiceName);

  /// Stored locale associated with [preferredTtsVoiceName], or `null`.
  String? get preferredTtsVoiceLocale;
  Future<void> savePreferredTtsVoiceLocale(String? localeTag);

  Future<void> saveOnboarding({
    required String displayName,
    required String learningFocusKey,
  });

  List<String> getDailyWordIds(String dateKey);
  Future<void> saveDailyWordIds(String dateKey, List<String> wordIds);

  List<String> getCompletedWordIds(String dateKey);
  Future<void> saveCompletedWordIds(String dateKey, List<String> wordIds);

  String? getReviewRecordsJson();
  Future<void> saveReviewRecordsJson(String json);

  String? getCorruptReviewRecordsBackupJson();
  Future<void> saveCorruptReviewRecordsBackupJson(String json);

  String? getPracticeAttemptsJson();
  Future<void> savePracticeAttemptsJson(String json);

  String? getSpeakingAttemptsJson();
  Future<void> saveSpeakingAttemptsJson(String json);

  String? getVocabularyExposureJson();
  Future<void> saveVocabularyExposureJson(String json);

  String? getLearningStreakJson();
  Future<void> saveLearningStreakJson(String json);

  String? getThirtyDayChallengeJson();
  Future<void> saveThirtyDayChallengeJson(String json);

  String? getPlacementAssessmentJson();
  Future<void> savePlacementAssessmentJson(String json);

  String? getMeaningLanguageCode();
  Future<void> saveMeaningLanguageCode(String languageCode);

  String? getAchievementsJson();
  Future<void> saveAchievementsJson(String json);

  String? getWeeklyChallengeJson();
  Future<void> saveWeeklyChallengeJson(String json);

  /// Returns all local calendar date keys that have saved daily words or
  /// completed daily word lists.
  Set<String> getAllDailyDateKeys();

  /// Stored JSON for the guest-to-cloud migration checkpoint, or `null`.
  String? getMigrationCheckpointJson();
  Future<void> saveMigrationCheckpointJson(String json);

  /// ISO-8601 timestamp of the latest local preference mutation, or `null` if
  /// not yet recorded.
  String? getPreferencesUpdatedAtIso();
  Future<void> savePreferencesUpdatedAtIso(String isoString);

  /// JSON list of dismissed recommendation IDs for local UX persistence.
  String? getDismissedRecommendationsJson();
  Future<void> saveDismissedRecommendationsJson(String json);

  /// JSON map of UID-scoped Terms and Conditions acceptance records
  /// (`{ "<uid>": { "version": "...", "acceptedAt": "..." } }`).
  String? getTermsAcceptanceJson();
  Future<void> saveTermsAcceptanceJson(String json);

  /// JSON object storing local notification preferences for the active scope.
  String? getNotificationPreferencesJson();
  Future<void> saveNotificationPreferencesJson(String json);
}

/// [SharedPreferences]-backed implementation of [PreferencesService].
///
/// When [namespace] is non-empty (production multi-user mode), EVERY key read,
/// written, removed, or enumerated by this instance is prefixed with
/// [namespace], preventing cross-account or guest/user data leakage.
class SharedPreferencesService implements PreferencesService {
  SharedPreferencesService(this._prefs, {this.namespace = ''});

  final SharedPreferences _prefs;
  final String namespace;

  String _scoped(String key) => '$namespace$key';

  @override
  String get storageScopeKey => namespace;

  @override
  bool get hasMeaningfulLearningData {
    if (getAllDailyDateKeys().any((d) => getCompletedWordIds(d).isNotEmpty)) {
      return true;
    }
    bool nonEmptyJson(String? raw) {
      if (raw == null) return false;
      final t = raw.trim();
      return t.isNotEmpty && t != '{}' && t != '[]';
    }

    return nonEmptyJson(getReviewRecordsJson()) ||
        nonEmptyJson(getPracticeAttemptsJson()) ||
        nonEmptyJson(getSpeakingAttemptsJson()) ||
        nonEmptyJson(getLearningStreakJson()) ||
        nonEmptyJson(getThirtyDayChallengeJson()) ||
        nonEmptyJson(getWeeklyChallengeJson()) ||
        nonEmptyJson(getAchievementsJson()) ||
        nonEmptyJson(getPlacementAssessmentJson());
  }

  static const String _onboardingCompleteKey = 'onboarding_complete';
  static const String _displayNameKey = 'learner_display_name';
  static const String _learningFocusKey = 'learner_focus';
  static const String _learningLevelKey = 'learner_level';
  static const String _preferredAccentLocaleKey = 'preferred_accent_locale';
  static const String _preferredTtsVoiceNameKey = 'preferred_tts_voice_name';
  static const String _preferredTtsVoiceLocaleKey =
      'preferred_tts_voice_locale';
  static const String _reviewRecordsKey = 'practice_review_records_v1';
  static const String _reviewRecordsCorruptBackupKey =
      'practice_review_records_corrupt_backup_v1';
  static const String _practiceAttemptsKey = 'practice_attempts_v1';
  static const String _speakingAttemptsKey = 'speaking_attempts_v1';
  static const String _vocabularyExposureKey = 'vocabulary_exposure_v1';
  static const String _learningStreakKey = 'learning_streak_v1';
  static const String _thirtyDayChallengeKey = 'thirty_day_challenge_v1';
  static const String _placementAssessmentKey = 'placement_assessment_v1';
  static const String _meaningLanguageKey = 'preferred_meaning_language';
  static const String _achievementsKey = 'achievements_v1';
  static const String _weeklyChallengeKey = 'weekly_challenge_v1';
  static const String _migrationCheckpointKey = 'cloud_migration_state_v1';
  static const String _preferencesUpdatedAtKey = 'preferences_updated_at_v1';
  static const String _dismissedRecommendationsKey =
      'dismissed_recommendations_v1';
  static const String _termsAcceptanceKey = 'legal_terms_acceptance_v1';
  static const String _notificationPreferencesKey =
      'notification_preferences_v1';

  static const String _dailyWordsPrefix = 'daily_words_';
  static const String _completedWordsPrefix = 'daily_completed_';

  static String _dailyWordIdsKey(String dateKey) =>
      '$_dailyWordsPrefix$dateKey';
  static String _completedWordIdsKey(String dateKey) =>
      '$_completedWordsPrefix$dateKey';

  Future<void> _touchPreferencesUpdatedAt() async {
    await _prefs.setString(
      _scoped(_preferencesUpdatedAtKey),
      DateTime.now().toUtc().toIso8601String(),
    );
  }

  @override
  bool get hasCompletedOnboarding =>
      _prefs.getBool(_scoped(_onboardingCompleteKey)) ?? false;

  @override
  String get displayName => _prefs.getString(_scoped(_displayNameKey)) ?? '';

  @override
  String get learningFocusKey =>
      _prefs.getString(_scoped(_learningFocusKey)) ?? 'everyday';

  @override
  String? get learningLevelKey => _prefs.getString(_scoped(_learningLevelKey));

  @override
  Future<void> saveLearningLevelKey(String levelKey) async {
    await _prefs.setString(_scoped(_learningLevelKey), levelKey);
    await _touchPreferencesUpdatedAt();
  }

  @override
  String? get preferredAccentLocale =>
      _prefs.getString(_scoped(_preferredAccentLocaleKey));

  @override
  Future<void> savePreferredAccentLocale(String? localeTag) async {
    if (localeTag == null || localeTag.trim().isEmpty) {
      await _prefs.remove(_scoped(_preferredAccentLocaleKey));
      await _touchPreferencesUpdatedAt();
      return;
    }
    await _prefs.setString(
      _scoped(_preferredAccentLocaleKey),
      localeTag.trim(),
    );
    await _touchPreferencesUpdatedAt();
  }

  @override
  String? get preferredTtsVoiceName =>
      _prefs.getString(_scoped(_preferredTtsVoiceNameKey));

  @override
  Future<void> savePreferredTtsVoiceName(String? voiceName) async {
    if (voiceName == null || voiceName.trim().isEmpty) {
      await _prefs.remove(_scoped(_preferredTtsVoiceNameKey));
      await _touchPreferencesUpdatedAt();
      return;
    }
    await _prefs.setString(
      _scoped(_preferredTtsVoiceNameKey),
      voiceName.trim(),
    );
    await _touchPreferencesUpdatedAt();
  }

  @override
  String? get preferredTtsVoiceLocale =>
      _prefs.getString(_scoped(_preferredTtsVoiceLocaleKey));

  @override
  Future<void> savePreferredTtsVoiceLocale(String? localeTag) async {
    if (localeTag == null || localeTag.trim().isEmpty) {
      await _prefs.remove(_scoped(_preferredTtsVoiceLocaleKey));
      await _touchPreferencesUpdatedAt();
      return;
    }
    await _prefs.setString(
      _scoped(_preferredTtsVoiceLocaleKey),
      localeTag.trim(),
    );
    await _touchPreferencesUpdatedAt();
  }

  @override
  Future<void> saveOnboarding({
    required String displayName,
    required String learningFocusKey,
  }) async {
    await _prefs.setBool(_scoped(_onboardingCompleteKey), true);
    await _prefs.setString(_scoped(_displayNameKey), displayName);
    await _prefs.setString(_scoped(_learningFocusKey), learningFocusKey);
    await _touchPreferencesUpdatedAt();
  }

  @override
  List<String> getDailyWordIds(String dateKey) {
    return List<String>.unmodifiable(
      _prefs.getStringList(_scoped(_dailyWordIdsKey(dateKey))) ?? const [],
    );
  }

  @override
  Future<void> saveDailyWordIds(String dateKey, List<String> wordIds) async {
    await _prefs.setStringList(_scoped(_dailyWordIdsKey(dateKey)), wordIds);
  }

  @override
  List<String> getCompletedWordIds(String dateKey) {
    return List<String>.unmodifiable(
      _prefs.getStringList(_scoped(_completedWordIdsKey(dateKey))) ?? const [],
    );
  }

  @override
  Future<void> saveCompletedWordIds(
    String dateKey,
    List<String> wordIds,
  ) async {
    await _prefs.setStringList(_scoped(_completedWordIdsKey(dateKey)), wordIds);
  }

  @override
  String? getReviewRecordsJson() =>
      _prefs.getString(_scoped(_reviewRecordsKey));

  @override
  Future<void> saveReviewRecordsJson(String json) async {
    await _prefs.setString(_scoped(_reviewRecordsKey), json);
  }

  @override
  String? getCorruptReviewRecordsBackupJson() =>
      _prefs.getString(_scoped(_reviewRecordsCorruptBackupKey));

  @override
  Future<void> saveCorruptReviewRecordsBackupJson(String json) async {
    await _prefs.setString(_scoped(_reviewRecordsCorruptBackupKey), json);
  }

  @override
  String? getPracticeAttemptsJson() =>
      _prefs.getString(_scoped(_practiceAttemptsKey));

  @override
  Future<void> savePracticeAttemptsJson(String json) async {
    await _prefs.setString(_scoped(_practiceAttemptsKey), json);
  }

  @override
  String? getSpeakingAttemptsJson() =>
      _prefs.getString(_scoped(_speakingAttemptsKey));

  @override
  Future<void> saveSpeakingAttemptsJson(String json) async {
    await _prefs.setString(_scoped(_speakingAttemptsKey), json);
  }

  @override
  String? getVocabularyExposureJson() =>
      _prefs.getString(_scoped(_vocabularyExposureKey));

  @override
  Future<void> saveVocabularyExposureJson(String json) async {
    await _prefs.setString(_scoped(_vocabularyExposureKey), json);
  }

  @override
  String? getLearningStreakJson() =>
      _prefs.getString(_scoped(_learningStreakKey));

  @override
  Future<void> saveLearningStreakJson(String json) async {
    await _prefs.setString(_scoped(_learningStreakKey), json);
  }

  @override
  String? getThirtyDayChallengeJson() =>
      _prefs.getString(_scoped(_thirtyDayChallengeKey));

  @override
  Future<void> saveThirtyDayChallengeJson(String json) async {
    await _prefs.setString(_scoped(_thirtyDayChallengeKey), json);
  }

  @override
  String? getPlacementAssessmentJson() =>
      _prefs.getString(_scoped(_placementAssessmentKey));

  @override
  Future<void> savePlacementAssessmentJson(String json) async {
    await _prefs.setString(_scoped(_placementAssessmentKey), json);
  }

  @override
  String? getMeaningLanguageCode() =>
      _prefs.getString(_scoped(_meaningLanguageKey));

  @override
  Future<void> saveMeaningLanguageCode(String languageCode) async {
    await _prefs.setString(_scoped(_meaningLanguageKey), languageCode.trim());
    await _touchPreferencesUpdatedAt();
  }

  @override
  String? getAchievementsJson() => _prefs.getString(_scoped(_achievementsKey));

  @override
  Future<void> saveAchievementsJson(String json) async {
    await _prefs.setString(_scoped(_achievementsKey), json);
  }

  @override
  String? getWeeklyChallengeJson() =>
      _prefs.getString(_scoped(_weeklyChallengeKey));

  @override
  Future<void> saveWeeklyChallengeJson(String json) async {
    await _prefs.setString(_scoped(_weeklyChallengeKey), json);
  }

  @override
  Set<String> getAllDailyDateKeys() {
    final keys = <String>{};
    final wordsPrefix = _scoped(_dailyWordsPrefix);
    final completedPrefix = _scoped(_completedWordsPrefix);
    for (final key in _prefs.getKeys()) {
      if (namespace.isEmpty && key.startsWith('scope__')) {
        continue;
      }
      if (key.startsWith(wordsPrefix)) {
        final dateKey = key.substring(wordsPrefix.length).trim();
        if (dateKey.isNotEmpty) keys.add(dateKey);
      } else if (key.startsWith(completedPrefix)) {
        final dateKey = key.substring(completedPrefix.length).trim();
        if (dateKey.isNotEmpty) keys.add(dateKey);
      }
    }
    return Set<String>.unmodifiable(keys);
  }

  @override
  String? getMigrationCheckpointJson() =>
      _prefs.getString(_scoped(_migrationCheckpointKey));

  @override
  Future<void> saveMigrationCheckpointJson(String json) async {
    await _prefs.setString(_scoped(_migrationCheckpointKey), json);
  }

  @override
  String? getPreferencesUpdatedAtIso() =>
      _prefs.getString(_scoped(_preferencesUpdatedAtKey));

  @override
  Future<void> savePreferencesUpdatedAtIso(String isoString) async {
    await _prefs.setString(_scoped(_preferencesUpdatedAtKey), isoString.trim());
  }

  @override
  String? getDismissedRecommendationsJson() =>
      _prefs.getString(_scoped(_dismissedRecommendationsKey));

  @override
  Future<void> saveDismissedRecommendationsJson(String json) async {
    await _prefs.setString(_scoped(_dismissedRecommendationsKey), json);
  }

  // Terms acceptance is already keyed globally by authenticated UID so it stays
  // un-namespaced at device level.
  @override
  String? getTermsAcceptanceJson() => _prefs.getString(_termsAcceptanceKey);

  @override
  Future<void> saveTermsAcceptanceJson(String json) async {
    await _prefs.setString(_termsAcceptanceKey, json);
  }

  @override
  String? getNotificationPreferencesJson() =>
      _prefs.getString(_scoped(_notificationPreferencesKey));

  @override
  Future<void> saveNotificationPreferencesJson(String json) async {
    await _prefs.setString(_scoped(_notificationPreferencesKey), json);
  }
}
