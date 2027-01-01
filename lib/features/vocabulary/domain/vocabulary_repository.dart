import 'daily_session.dart';
import 'vocabulary_word.dart';

/// Repository contract isolating vocabulary data access and daily session
/// persistence from application controllers and UI widgets.
abstract interface class VocabularyRepository {
  /// Returns all published words in deterministic alphabetical order.
  Future<List<VocabularyWord>> getAllPublishedWords();

  /// Returns a single published word by [wordId], or `null` if not found.
  Future<VocabularyWord?> getWordById(String wordId);

  /// Searches published words case-insensitively by word, definition, or
  /// part of speech.
  Future<List<VocabularyWord>> searchWords(String query);

  /// Returns a stable 10-word session for the local calendar date of [now].
  ///
  /// When [preferredDifficulty] is provided, words matching that difficulty are
  /// prioritized and persisted per date+level without discarding completed word
  /// records stored for [now]'s date. Repeated calls and app restarts on the
  /// same local date and level must return the same ordered list of words.
  Future<DailySession> getOrCreateDailySession({
    DateTime? now,
    WordDifficulty? preferredDifficulty,
  });

  /// Toggles completion state for [wordId] on [dateKey] and returns the
  /// updated completed word IDs.
  Future<Set<String>> toggleWordCompleted({
    required String dateKey,
    required String wordId,
  });

  /// Returns the set of completed word IDs recorded for [dateKey].
  Future<Set<String>> getCompletedWordIds(String dateKey);
}
