import 'package:shared_preferences/shared_preferences.dart';

/// Abstraction for small, non-sensitive local preferences and daily progress.
abstract interface class PreferencesService {
  bool get hasCompletedOnboarding;
  String get displayName;
  String get learningFocusKey;

  Future<void> saveOnboarding({
    required String displayName,
    required String learningFocusKey,
  });

  List<String> getDailyWordIds(String dateKey);
  Future<void> saveDailyWordIds(String dateKey, List<String> wordIds);

  List<String> getCompletedWordIds(String dateKey);
  Future<void> saveCompletedWordIds(String dateKey, List<String> wordIds);
}

/// [SharedPreferences]-backed implementation of [PreferencesService].
class SharedPreferencesService implements PreferencesService {
  SharedPreferencesService(this._prefs);

  final SharedPreferences _prefs;

  static const String _onboardingCompleteKey = 'onboarding_complete';
  static const String _displayNameKey = 'learner_display_name';
  static const String _learningFocusKey = 'learner_focus';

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
}
