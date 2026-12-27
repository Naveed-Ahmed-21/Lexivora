import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/core/services/preferences_service.dart';
import 'package:lexivora/core/services/tts_service.dart';

/// In-memory fake for [PreferencesService] used in unit and widget tests.
class FakePreferencesService implements PreferencesService {
  FakePreferencesService({
    this.hasCompletedOnboarding = false,
    this.displayName = '',
    this.learningFocusKey = 'everyday',
  });

  @override
  bool hasCompletedOnboarding;

  @override
  String displayName;

  @override
  String learningFocusKey;

  final Map<String, List<String>> _dailyWords = {};
  final Map<String, List<String>> _completedWords = {};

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
}

/// Fake [TtsService] allowing tests to inspect calls and simulate failures.
class FakeTtsService implements TtsService {
  FakeTtsService({this.failureToThrow, this.speakFuture});

  AppFailure? failureToThrow;
  Future<void>? speakFuture;

  final List<String> spokenTexts = [];
  int stopCalls = 0;
  int disposeCalls = 0;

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
