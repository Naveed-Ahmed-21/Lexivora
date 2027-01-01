import 'dart:math';

import '../../../core/errors/app_failure.dart';
import '../../../core/services/preferences_service.dart';
import '../../../core/utils/date_key.dart';
import '../../practice/data/local_vocabulary_exposure_repository.dart';
import '../../practice/domain/vocabulary_exposure.dart';
import '../domain/daily_session.dart';
import '../domain/vocabulary_repository.dart';
import '../domain/vocabulary_search.dart';
import '../domain/vocabulary_word.dart';
import 'local_vocabulary_seed.dart';
import 'pronunciations/vocabulary_pronunciations.dart';
import 'translations/vocabulary_translations.dart';

/// Deterministic local [VocabularyRepository] backed by a curated starter
/// dataset and [PreferencesService].
class LocalVocabularyRepository implements VocabularyRepository {
  LocalVocabularyRepository({
    required PreferencesService preferencesService,
    List<VocabularyWord> words = kStarterVocabularyWords,
  }) : _preferences = preferencesService,
       _words = List<VocabularyWord>.unmodifiable(
         attachPronunciations(
           attachLocalizedMeanings(
             words.where((word) => word.isPublished).toList(),
           ),
         )..sort((a, b) => a.normalizedWord.compareTo(b.normalizedWord)),
       );

  final PreferencesService _preferences;
  final List<VocabularyWord> _words;

  @override
  Future<List<VocabularyWord>> getAllPublishedWords() async {
    return _words;
  }

  @override
  Future<VocabularyWord?> getWordById(String wordId) async {
    for (final word in _words) {
      if (word.id == wordId) return word;
    }
    return null;
  }

  @override
  Future<List<VocabularyWord>> searchWords(String query) async {
    return VocabularySearch.searchDirect(_words, query);
  }

  @override
  Future<DailySession> getOrCreateDailySession({
    DateTime? now,
    WordDifficulty? preferredDifficulty,
  }) async {
    final dateKey = DateKey.fromLocalDate(now ?? DateTime.now());
    final sessionKey = preferredDifficulty == null
        ? dateKey
        : '${dateKey}_${preferredDifficulty.name}';
    final savedIds = _preferences.getDailyWordIds(sessionKey);

    List<VocabularyWord> selectedWords;
    if (savedIds.isNotEmpty) {
      final byId = {for (final word in _words) word.id: word};
      selectedWords = savedIds
          .map((id) => byId[id])
          .whereType<VocabularyWord>()
          .toList();
    } else {
      selectedWords = const [];
    }

    if (selectedWords.length !=
        min(DailySession.targetWordCount, _words.length)) {
      final referenceNow = now ?? DateTime.now();
      Map<String, VocabularyExposureRecord> exposureRecords = const {};
      final exposureRepo = LocalVocabularyExposureRepository(
        preferencesService: _preferences,
      );
      var storageCorrupt = false;
      try {
        exposureRecords = exposureRepo.readRecordsSync();
      } on StorageFailure {
        storageCorrupt = true;
      }

      selectedWords = selectWordsForDate(
        words: _words,
        dateKey: sessionKey,
        count: DailySession.targetWordCount,
        preferredDifficulty: preferredDifficulty,
        exposureRecords: exposureRecords,
        now: referenceNow,
      );
      await _preferences.saveDailyWordIds(
        sessionKey,
        selectedWords.map((word) => word.id).toList(),
      );
      if (!storageCorrupt) {
        try {
          await exposureRepo.recordExposures(
            itemIds: selectedWords.map((word) => word.id),
            activityType: ExposureActivityType.dailyVocabulary,
            now: referenceNow,
            sessionId: sessionKey,
          );
        } on StorageFailure {
          // Never block daily vocabulary delivery if exposure storage fails.
        }
      }
    }

    final completedIds = _preferences.getCompletedWordIds(dateKey).toSet();
    final validWordIds = selectedWords.map((word) => word.id).toSet();
    completedIds.retainWhere(validWordIds.contains);

    return DailySession(
      dateKey: dateKey,
      words: selectedWords,
      completedWordIds: completedIds,
    );
  }

  @override
  Future<Set<String>> toggleWordCompleted({
    required String dateKey,
    required String wordId,
  }) async {
    final current = _preferences.getCompletedWordIds(dateKey).toSet();
    if (current.contains(wordId)) {
      current.remove(wordId);
    } else {
      current.add(wordId);
    }

    final sorted = current.toList()..sort();
    await _preferences.saveCompletedWordIds(dateKey, sorted);
    return Set<String>.unmodifiable(sorted);
  }

  @override
  Future<Set<String>> getCompletedWordIds(String dateKey) async {
    return Set<String>.unmodifiable(_preferences.getCompletedWordIds(dateKey));
  }

  /// Deterministically picks [count] distinct words for [dateKey].
  ///
  /// When [preferredDifficulty] is supplied, words matching that difficulty are
  /// shuffled and chosen first; other difficulties only fill remaining slots if
  /// fewer than [count] matching words exist.
  static List<VocabularyWord> selectWordsForDate({
    required List<VocabularyWord> words,
    required String dateKey,
    int count = DailySession.targetWordCount,
    WordDifficulty? preferredDifficulty,
    Map<String, VocabularyExposureRecord> exposureRecords = const {},
    DateTime? now,
    Set<String> dueWordIds = const {},
  }) {
    if (words.isEmpty || count <= 0) return const [];

    if (exposureRecords.isNotEmpty || dueWordIds.isNotEmpty) {
      final ranked = VocabularyExposurePolicy.rankWords(
        words: words,
        activityType: ExposureActivityType.dailyVocabulary,
        seedKey: dateKey,
        preferredDifficulty: preferredDifficulty,
        exposureRecords: exposureRecords,
        now: now,
        dueWordIds: dueWordIds,
      );
      return List<VocabularyWord>.unmodifiable(
        ranked.take(min(count, ranked.length)),
      );
    }

    final random = Random(DateKey.stableHash(dateKey));
    List<VocabularyWord> shuffledCopy(List<VocabularyWord> source) {
      final pool = List<VocabularyWord>.from(source)
        ..sort((a, b) => a.id.compareTo(b.id));
      for (var i = pool.length - 1; i > 0; i--) {
        final j = random.nextInt(i + 1);
        final temp = pool[i];
        pool[i] = pool[j];
        pool[j] = temp;
      }
      return pool;
    }

    final ordered = preferredDifficulty == null
        ? shuffledCopy(words)
        : [
            ...shuffledCopy(
              words
                  .where((word) => word.difficulty == preferredDifficulty)
                  .toList(),
            ),
            ...shuffledCopy(
              words
                  .where((word) => word.difficulty != preferredDifficulty)
                  .toList(),
            ),
          ];

    return List<VocabularyWord>.unmodifiable(
      ordered.take(min(count, ordered.length)),
    );
  }
}
