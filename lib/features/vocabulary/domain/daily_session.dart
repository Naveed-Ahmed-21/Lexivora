import 'vocabulary_word.dart';

/// Immutable representation of a learner's daily 10-word session.
class DailySession {
  DailySession({
    required this.dateKey,
    required List<VocabularyWord> words,
    required Set<String> completedWordIds,
  }) : words = List<VocabularyWord>.unmodifiable(words),
       completedWordIds = Set<String>.unmodifiable(completedWordIds);

  static const int targetWordCount = 10;

  final String dateKey;
  final List<VocabularyWord> words;
  final Set<String> completedWordIds;

  int get completedCount =>
      words.where((word) => completedWordIds.contains(word.id)).length;

  int get totalCount => words.length;

  double get progress =>
      totalCount == 0 ? 0.0 : (completedCount / totalCount).clamp(0.0, 1.0);

  bool get isComplete => totalCount > 0 && completedCount >= totalCount;

  bool isWordCompleted(String wordId) => completedWordIds.contains(wordId);

  DailySession copyWith({
    String? dateKey,
    List<VocabularyWord>? words,
    Set<String>? completedWordIds,
  }) {
    return DailySession(
      dateKey: dateKey ?? this.dateKey,
      words: words ?? this.words,
      completedWordIds: completedWordIds ?? this.completedWordIds,
    );
  }
}
