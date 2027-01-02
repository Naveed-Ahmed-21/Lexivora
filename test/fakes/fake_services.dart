import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/core/services/english_accent.dart';
import 'package:lexivora/core/services/preferences_service.dart';
import 'package:lexivora/core/services/speech_recognition_service.dart';
import 'package:lexivora/core/services/tts_service.dart';
import 'package:lexivora/core/services/tts_voice_option.dart';

/// In-memory fake for [PreferencesService] used in unit and widget tests.
class FakePreferencesService implements PreferencesService {
  FakePreferencesService({
    this.hasCompletedOnboarding = false,
    this.displayName = '',
    this.learningFocusKey = 'everyday',
    this.learningLevelKey,
  });

  @override
  String get storageScopeKey => '';

  @override
  bool get hasMeaningfulLearningData {
    if (_completedWords.values.any((ids) => ids.isNotEmpty)) return true;
    bool nonEmptyJson(String? raw) {
      if (raw == null) return false;
      final t = raw.trim();
      return t.isNotEmpty && t != '{}' && t != '[]';
    }

    return nonEmptyJson(_reviewRecordsJson) ||
        nonEmptyJson(_practiceAttemptsJson) ||
        nonEmptyJson(_speakingAttemptsJson) ||
        nonEmptyJson(_learningStreakJson) ||
        nonEmptyJson(_thirtyDayChallengeJson) ||
        nonEmptyJson(_weeklyChallengeJson) ||
        nonEmptyJson(_achievementsJson) ||
        nonEmptyJson(_placementAssessmentJson);
  }

  @override
  bool hasCompletedOnboarding;

  @override
  String displayName;

  @override
  String learningFocusKey;

  @override
  String? learningLevelKey;

  @override
  String? preferredAccentLocale;

  @override
  String? preferredTtsVoiceName;

  @override
  String? preferredTtsVoiceLocale;

  String? _reviewRecordsJson;
  String? _corruptReviewRecordsBackupJson;
  String? _practiceAttemptsJson;
  String? _speakingAttemptsJson;
  String? _vocabularyExposureJson;
  String? _learningStreakJson;
  String? _thirtyDayChallengeJson;
  String? _placementAssessmentJson;
  String? _meaningLanguageCode;
  String? _achievementsJson;
  String? _weeklyChallengeJson;
  String? _migrationCheckpointJson;
  String? _preferencesUpdatedAtIso;
  String? _dismissedRecommendationsJson;
  String? _termsAcceptanceJson;
  String? _notificationPreferencesJson;

  final Map<String, List<String>> _dailyWords = {};
  final Map<String, List<String>> _completedWords = {};

  void _touchPreferencesUpdatedAt() {
    _preferencesUpdatedAtIso = DateTime.now().toUtc().toIso8601String();
  }

  @override
  Future<void> saveLearningLevelKey(String levelKey) async {
    learningLevelKey = levelKey;
    _touchPreferencesUpdatedAt();
  }

  @override
  Future<void> savePreferredAccentLocale(String? localeTag) async {
    preferredAccentLocale = localeTag;
    _touchPreferencesUpdatedAt();
  }

  @override
  Future<void> savePreferredTtsVoiceName(String? voiceName) async {
    preferredTtsVoiceName = voiceName;
    _touchPreferencesUpdatedAt();
  }

  @override
  Future<void> savePreferredTtsVoiceLocale(String? localeTag) async {
    preferredTtsVoiceLocale = localeTag;
    _touchPreferencesUpdatedAt();
  }

  @override
  Future<void> saveOnboarding({
    required String displayName,
    required String learningFocusKey,
  }) async {
    hasCompletedOnboarding = true;
    this.displayName = displayName;
    this.learningFocusKey = learningFocusKey;
    _touchPreferencesUpdatedAt();
  }

  @override
  List<String> getDailyWordIds(String dateKey) {
    return List<String>.unmodifiable(_dailyWords[dateKey] ?? const []);
  }

  @override
  Future<void> saveDailyWordIds(String dateKey, List<String> wordIds) async {
    _dailyWords[dateKey] = List<String>.from(wordIds);
  }

  @override
  List<String> getCompletedWordIds(String dateKey) {
    return List<String>.unmodifiable(_completedWords[dateKey] ?? const []);
  }

  @override
  Future<void> saveCompletedWordIds(
    String dateKey,
    List<String> wordIds,
  ) async {
    _completedWords[dateKey] = List<String>.from(wordIds);
  }

  @override
  String? getReviewRecordsJson() => _reviewRecordsJson;

  @override
  Future<void> saveReviewRecordsJson(String json) async {
    _reviewRecordsJson = json;
  }

  @override
  String? getCorruptReviewRecordsBackupJson() =>
      _corruptReviewRecordsBackupJson;

  @override
  Future<void> saveCorruptReviewRecordsBackupJson(String json) async {
    _corruptReviewRecordsBackupJson = json;
  }

  @override
  String? getPracticeAttemptsJson() => _practiceAttemptsJson;

  @override
  Future<void> savePracticeAttemptsJson(String json) async {
    _practiceAttemptsJson = json;
  }

  @override
  String? getSpeakingAttemptsJson() => _speakingAttemptsJson;

  @override
  Future<void> saveSpeakingAttemptsJson(String json) async {
    _speakingAttemptsJson = json;
  }

  @override
  String? getVocabularyExposureJson() => _vocabularyExposureJson;

  @override
  Future<void> saveVocabularyExposureJson(String json) async {
    _vocabularyExposureJson = json;
  }

  @override
  String? getLearningStreakJson() => _learningStreakJson;

  @override
  Future<void> saveLearningStreakJson(String json) async {
    _learningStreakJson = json;
  }

  @override
  String? getThirtyDayChallengeJson() => _thirtyDayChallengeJson;

  @override
  Future<void> saveThirtyDayChallengeJson(String json) async {
    _thirtyDayChallengeJson = json;
  }

  @override
  String? getPlacementAssessmentJson() => _placementAssessmentJson;

  @override
  Future<void> savePlacementAssessmentJson(String json) async {
    _placementAssessmentJson = json;
  }

  @override
  String? getMeaningLanguageCode() => _meaningLanguageCode;

  @override
  Future<void> saveMeaningLanguageCode(String languageCode) async {
    _meaningLanguageCode = languageCode;
    _touchPreferencesUpdatedAt();
  }

  @override
  String? getAchievementsJson() => _achievementsJson;

  @override
  Future<void> saveAchievementsJson(String json) async {
    _achievementsJson = json;
  }

  @override
  String? getWeeklyChallengeJson() => _weeklyChallengeJson;

  @override
  Future<void> saveWeeklyChallengeJson(String json) async {
    _weeklyChallengeJson = json;
  }

  @override
  Set<String> getAllDailyDateKeys() {
    return Set<String>.unmodifiable({
      ..._dailyWords.keys,
      ..._completedWords.keys,
    });
  }

  @override
  String? getMigrationCheckpointJson() => _migrationCheckpointJson;

  @override
  Future<void> saveMigrationCheckpointJson(String json) async {
    _migrationCheckpointJson = json;
  }

  @override
  String? getPreferencesUpdatedAtIso() => _preferencesUpdatedAtIso;

  @override
  Future<void> savePreferencesUpdatedAtIso(String isoString) async {
    _preferencesUpdatedAtIso = isoString.trim();
  }

  @override
  String? getDismissedRecommendationsJson() => _dismissedRecommendationsJson;

  @override
  Future<void> saveDismissedRecommendationsJson(String json) async {
    _dismissedRecommendationsJson = json;
  }

  @override
  String? getTermsAcceptanceJson() => _termsAcceptanceJson;

  @override
  Future<void> saveTermsAcceptanceJson(String json) async {
    _termsAcceptanceJson = json;
  }

  @override
  String? getNotificationPreferencesJson() => _notificationPreferencesJson;

  @override
  Future<void> saveNotificationPreferencesJson(String json) async {
    _notificationPreferencesJson = json;
  }
}

/// Fake [SpeechRecognitionService] for deterministic unit and widget tests.
class FakeSpeechRecognitionService implements SpeechRecognitionService {
  FakeSpeechRecognitionService({
    this.available = true,
    this.permissionGranted = true,
    this.initializeFailure,
    this.startFailure,
  });

  bool available;
  bool permissionGranted;
  AppFailure? initializeFailure;
  AppFailure? startFailure;

  bool _isListening = false;
  int initializeCalls = 0;
  int startCalls = 0;
  int stopCalls = 0;
  int cancelCalls = 0;
  int disposeCalls = 0;

  SpeechResultCallback? _onResult;
  SpeechErrorCallback? _onError;
  SpeechStatusCallback? _onStatus;

  @override
  bool get isAvailable => available;

  @override
  bool get isListening => _isListening;

  @override
  Future<bool> hasPermission() async => permissionGranted;

  @override
  Future<bool> initialize() async {
    initializeCalls++;
    final failure = initializeFailure;
    if (failure != null) throw failure;
    if (!permissionGranted) {
      throw const SpeechRecognitionFailure(
        'Microphone permission denied.',
        kind: SpeechRecognitionErrorKind.permissionDenied,
      );
    }
    if (!available) {
      throw const SpeechRecognitionFailure(
        'Speech recognition is unavailable on this device.',
        kind: SpeechRecognitionErrorKind.unavailable,
      );
    }
    return true;
  }

  @override
  Future<void> startListening({
    required SpeechResultCallback onResult,
    required SpeechErrorCallback onError,
    required SpeechStatusCallback onStatus,
    Duration listenFor = const Duration(seconds: 15),
    Duration pauseFor = const Duration(seconds: 3),
    String? localeId,
    bool useDictationMode = false,
  }) async {
    startCalls++;
    if (!available || !permissionGranted || initializeFailure != null) {
      await initialize();
    }
    final failure = startFailure;
    if (failure != null) throw failure;

    _isListening = true;
    _onResult = onResult;
    _onError = onError;
    _onStatus = onStatus;
    _onStatus?.call(SpeechRecognitionStatus.listening);
  }

  @override
  Future<void> stopListening() async {
    stopCalls++;
    _isListening = false;
    _onStatus?.call(SpeechRecognitionStatus.notListening);
  }

  @override
  Future<void> cancelListening() async {
    cancelCalls++;
    _isListening = false;
    _onResult = null;
    _onError = null;
    _onStatus = null;
  }

  @override
  Future<void> dispose() async {
    disposeCalls++;
    await cancelListening();
  }

  void emitPartial(String text) {
    _onResult?.call(
      SpeechRecognitionResultEvent(recognizedWords: text, isFinal: false),
    );
  }

  void emitFinal(String text) {
    _isListening = false;
    _onResult?.call(
      SpeechRecognitionResultEvent(recognizedWords: text, isFinal: true),
    );
    _onStatus?.call(SpeechRecognitionStatus.done);
  }

  void emitError(
    SpeechRecognitionErrorKind kind,
    String message, {
    bool permanent = true,
  }) {
    _isListening = false;
    _onError?.call(
      SpeechRecognitionErrorEvent(
        kind: kind,
        message: message,
        permanent: permanent,
      ),
    );
  }

  void emitStatus(SpeechRecognitionStatus status) {
    if (status == SpeechRecognitionStatus.done ||
        status == SpeechRecognitionStatus.notListening) {
      _isListening = false;
    }
    _onStatus?.call(status);
  }
}

/// Fake [TtsService] allowing tests to inspect calls and simulate failures.
class FakeTtsService implements TtsService {
  FakeTtsService({
    this.failureToThrow,
    this.speakFuture,
    List<EnglishAccent>? availableAccents,
    List<TtsVoiceOption>? availableVoices,
  }) : availableAccents =
           availableAccents ??
           const [
             EnglishAccent.india,
             EnglishAccent.unitedKingdom,
             EnglishAccent.unitedStates,
           ],
       availableVoices =
           availableVoices ??
           const [
             TtsVoiceOption(
               name: 'en-in-x-end-local',
               locale: 'en-IN',
               displayLabel: 'Voice 1 — Primary (en-IN)',
               engineIdentifier: 'en-in-x-end-local (on-device)',
             ),
             TtsVoiceOption(
               name: 'en-in-x-ene-local',
               locale: 'en-IN',
               displayLabel: 'Voice 2 — Alternate (en-IN)',
               engineIdentifier: 'en-in-x-ene-local (on-device)',
             ),
             TtsVoiceOption(
               name: 'en-us-x-sfg-local',
               locale: 'en-US',
               displayLabel: 'Voice 3 — Option 3 (en-US)',
               engineIdentifier: 'en-us-x-sfg-local (on-device)',
             ),
           ];

  AppFailure? failureToThrow;
  Future<void>? speakFuture;
  List<EnglishAccent> availableAccents;
  List<TtsVoiceOption> availableVoices;

  final List<String> spokenTexts = [];
  final List<String?> appliedLocales = [];
  final List<TtsVoiceOption?> appliedVoices = [];
  final List<TtsVoiceOption> previewedVoices = [];
  String? _activeLocale;
  TtsVoiceOption? _activeVoice;
  int stopCalls = 0;
  int disposeCalls = 0;

  @override
  String? get activeLocale => _activeLocale;

  @override
  TtsVoiceOption? get activeVoice => _activeVoice;

  @override
  Future<List<EnglishAccent>> getAvailableEnglishAccents() async {
    return List<EnglishAccent>.unmodifiable(availableAccents);
  }

  @override
  Future<List<TtsVoiceOption>> getAvailableEnglishVoices({
    String? localeTag,
  }) async {
    if (localeTag == null || localeTag.trim().isEmpty) {
      return List<TtsVoiceOption>.unmodifiable(availableVoices);
    }
    final normalized = localeTag.trim().replaceAll('_', '-').toLowerCase();
    final exact = availableVoices
        .where((v) => v.normalizedLocale.toLowerCase() == normalized)
        .toList();
    return List<TtsVoiceOption>.unmodifiable(
      exact.isNotEmpty ? exact : availableVoices,
    );
  }

  @override
  Future<void> setPreferredVoice(TtsVoiceOption? voice) async {
    appliedVoices.add(voice);
    _activeVoice = voice;
  }

  @override
  Future<void> previewVoice(TtsVoiceOption voice) async {
    previewedVoices.add(voice);
    await speak(TtsVoiceCurator.previewSentence);
  }

  @override
  Future<void> setPreferredLocale(String? localeTag) async {
    appliedLocales.add(localeTag);
    _activeLocale = localeTag;
  }

  @override
  Future<void> speak(String text) async {
    spokenTexts.add(text);
    final error = failureToThrow;
    if (error != null) {
      throw error;
    }
    final pending = speakFuture;
    if (pending != null) {
      await pending;
    }
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }

  @override
  Future<void> dispose() async {
    disposeCalls++;
  }
}
