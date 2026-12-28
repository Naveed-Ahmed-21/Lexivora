import 'package:shared_preferences/shared_preferences.dart';

/// Abstraction for small, non-sensitive local preferences and daily progress.
abstract interface class PreferencesService {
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
}

/// [SharedPreferences]-backed implementation of [PreferencesService].
class SharedPreferencesService implements PreferencesService {
  SharedPreferencesService(this._prefs);

  final SharedPreferences _prefs;

  static const String _onboardingCompleteKey = 'onboarding_complete';
  static const String _displayNameKey = 'learner_display_name';
  static const String _learningFocusKey = 'learner_focus';
  static const String _learningLevelKey = 'learner_level';
  static const String _preferredAccentLocaleKey = 'preferred_accent_locale';
  static const String _reviewRecordsKey = 'practice_review_records_v1';
  static const String _reviewRecordsCorruptBackupKey =
      'practice_review_records_corrupt_backup_v1';
  static const String _practiceAttemptsKey = 'practice_attempts_v1';
  static const String _speakingAttemptsKey = 'speaking_attempts_v1';

  static String _dailyWordIdsKey(String dateKey) => 'daily_words_$dateKey';
  static String _completedWordIdsKey(String dateKey) =>
      'daily_completed_$dateKey';

  @override
  bool get hasCompletedOnboarding =>
      _prefs.getBool(_onboardingCompleteKey) ?? false;

  @override
  String get displayName => _prefs.getString(_displayNameKey) ?? '';

  @override
  String get learningFocusKey =>
      _prefs.getString(_learningFocusKey) ?? 'everyday';

  @override
  String? get learningLevelKey => _prefs.getString(_learningLevelKey);

  @override
  Future<void> saveLearningLevelKey(String levelKey) async {
    await _prefs.setString(_learningLevelKey, levelKey);
  }

  @override
  String? get preferredAccentLocale =>
      _prefs.getString(_preferredAccentLocaleKey);

  @override
  Future<void> savePreferredAccentLocale(String? localeTag) async {
    if (localeTag == null || localeTag.trim().isEmpty) {
      await _prefs.remove(_preferredAccentLocaleKey);
      return;
    }
    await _prefs.setString(_preferredAccentLocaleKey, localeTag.trim());
  }

  @override
  Future<void> saveOnboarding({
    required String displayName,
    required String learningFocusKey,
  }) async {
    await _prefs.setBool(_onboardingCompleteKey, true);
    await _prefs.setString(_displayNameKey, displayName);
    await _prefs.setString(_learningFocusKey, learningFocusKey);
  }

  @override
  List<String> getDailyWordIds(String dateKey) {
    return List<String>.unmodifiable(
      _prefs.getStringList(_dailyWordIdsKey(dateKey)) ?? const [],
    );
  }

  @override
  Future<void> saveDailyWordIds(String dateKey, List<String> wordIds) async {
    await _prefs.setStringList(_dailyWordIdsKey(dateKey), wordIds);
  }

  @override
  List<String> getCompletedWordIds(String dateKey) {
    return List<String>.unmodifiable(
      _prefs.getStringList(_completedWordIdsKey(dateKey)) ?? const [],
    );
  }

  @override
  Future<void> saveCompletedWordIds(
    String dateKey,
    List<String> wordIds,
  ) async {
    await _prefs.setStringList(_completedWordIdsKey(dateKey), wordIds);
  }

  @override
  String? getReviewRecordsJson() => _prefs.getString(_reviewRecordsKey);

  @override
  Future<void> saveReviewRecordsJson(String json) async {
    await _prefs.setString(_reviewRecordsKey, json);
  }

  @override
  String? getCorruptReviewRecordsBackupJson() =>
      _prefs.getString(_reviewRecordsCorruptBackupKey);

  @override
  Future<void> saveCorruptReviewRecordsBackupJson(String json) async {
    await _prefs.setString(_reviewRecordsCorruptBackupKey, json);
  }

  @override
  String? getPracticeAttemptsJson() => _prefs.getString(_practiceAttemptsKey);

  @override
  Future<void> savePracticeAttemptsJson(String json) async {
    await _prefs.setString(_practiceAttemptsKey, json);
  }

  @override
  String? getSpeakingAttemptsJson() => _prefs.getString(_speakingAttemptsKey);

  @override
  Future<void> saveSpeakingAttemptsJson(String json) async {
    await _prefs.setString(_speakingAttemptsKey, json);
  }
}
