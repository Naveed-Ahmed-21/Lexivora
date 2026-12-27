import 'dart:math';

import '../../../core/services/preferences_service.dart';
import '../../../core/utils/date_key.dart';
import '../domain/daily_session.dart';
import '../domain/vocabulary_repository.dart';
import '../domain/vocabulary_word.dart';
import 'local_vocabulary_seed.dart';

/// Deterministic local [VocabularyRepository] backed by a curated starter
/// dataset and [PreferencesService].
class LocalVocabularyRepository implements VocabularyRepository {
  LocalVocabularyRepository({
    required PreferencesService preferencesService,
    List<VocabularyWord> words = kStarterVocabularyWords,
  }) : _preferences = preferencesService,
       _words = List<VocabularyWord>.unmodifiable(
         words.where((word) => word.isPublished).toList()
           ..sort((a, b) => a.normalizedWord.compareTo(b.normalizedWord)),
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
    final normalizedQuery = query.trim().toLowerCase();
    if (normalizedQuery.isEmpty) return _words;

    return List<VocabularyWord>.unmodifiable(
      _words.where((word) {
        return word.normalizedWord.contains(normalizedQuery) ||
            word.definition.toLowerCase().contains(normalizedQuery) ||
            word.partOfSpeech.toLowerCase().contains(normalizedQuery) ||
            word.synonyms.any(
              (synonym) => synonym.toLowerCase().contains(normalizedQuery),
            );
      }),
    );
  }

  @override
  Future<DailySession> getOrCreateDailySession({DateTime? now}) async {
    final dateKey = DateKey.fromLocalDate(now ?? DateTime.now());
    final savedIds = _preferences.getDailyWordIds(dateKey);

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
      selectedWords = selectWordsForDate(
        words: _words,
        dateKey: dateKey,
        count: DailySession.targetWordCount,
      );
      await _preferences.saveDailyWordIds(
        dateKey,
        selectedWords.map((word) => word.id).toList(),
      );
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
  /// Shuffles a copy using a seeded PRNG derived from FNV-1a hashing of
  /// [dateKey] so selection is identical across app restarts and refreshes on
  /// the same calendar day, and varies cleanly across different dates.
  static List<VocabularyWord> selectWordsForDate({
    required List<VocabularyWord> words,
    required String dateKey,
    int count = DailySession.targetWordCount,
  }) {
    if (words.isEmpty || count <= 0) return const [];

    final pool = List<VocabularyWord>.from(words)
      ..sort((a, b) => a.id.compareTo(b.id));
    final random = Random(DateKey.stableHash(dateKey));
    for (var i = pool.length - 1; i > 0; i--) {
      final j = random.nextInt(i + 1);
      final temp = pool[i];
      pool[i] = pool[j];
      pool[j] = temp;
    }

    return List<VocabularyWord>.unmodifiable(
      pool.take(min(count, pool.length)),
    );
  }
}
