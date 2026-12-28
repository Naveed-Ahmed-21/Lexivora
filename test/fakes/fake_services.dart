import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/core/services/english_accent.dart';
import 'package:lexivora/core/services/preferences_service.dart';
import 'package:lexivora/core/services/speech_recognition_service.dart';
import 'package:lexivora/core/services/tts_service.dart';

/// In-memory fake for [PreferencesService] used in unit and widget tests.
class FakePreferencesService implements PreferencesService {
  FakePreferencesService({
    this.hasCompletedOnboarding = false,
    this.displayName = '',
    this.learningFocusKey = 'everyday',
    this.learningLevelKey,
  });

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

  String? _reviewRecordsJson;
  String? _corruptReviewRecordsBackupJson;
  String? _practiceAttemptsJson;
  String? _speakingAttemptsJson;

  final Map<String, List<String>> _dailyWords = {};
  final Map<String, List<String>> _completedWords = {};

  @override
  Future<void> saveLearningLevelKey(String levelKey) async {
    learningLevelKey = levelKey;
  }

  @override
  Future<void> savePreferredAccentLocale(String? localeTag) async {
    preferredAccentLocale = localeTag;
  }

  @override
  Future<void> saveOnboarding({
    required String displayName,
    required String learningFocusKey,
  }) async {
    hasCompletedOnboarding = true;
    this.displayName = displayName;
    this.learningFocusKey = learningFocusKey;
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
  }) : availableAccents =
           availableAccents ??
           const [
             EnglishAccent.india,
             EnglishAccent.unitedKingdom,
             EnglishAccent.unitedStates,
           ];

  AppFailure? failureToThrow;
  Future<void>? speakFuture;
  List<EnglishAccent> availableAccents;

  final List<String> spokenTexts = [];
  final List<String?> appliedLocales = [];
  String? _activeLocale;
  int stopCalls = 0;
  int disposeCalls = 0;

  @override
  String? get activeLocale => _activeLocale;

  @override
  Future<List<EnglishAccent>> getAvailableEnglishAccents() async {
    return List<EnglishAccent>.unmodifiable(availableAccents);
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
