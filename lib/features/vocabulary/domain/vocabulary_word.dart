/// Difficulty tier for a curated vocabulary entry.
enum WordDifficulty {
  beginner('Beginner'),
  intermediate('Intermediate'),
  advanced('Advanced');

  const WordDifficulty(this.label);

  final String label;

  static WordDifficulty fromKey(String? value) {
    return switch (value?.toLowerCase()) {
      'beginner' => WordDifficulty.beginner,
      'advanced' => WordDifficulty.advanced,
      _ => WordDifficulty.intermediate,
    };
  }
}

/// Immutable domain model aligned with `docs/DATA_MODEL.md` §3.
class VocabularyWord {
  const VocabularyWord({
    required this.id,
    required this.word,
    required this.normalizedWord,
    required this.partOfSpeech,
    required this.definition,
    this.phonetic,
    this.examples = const [],
    this.synonyms = const [],
    this.antonyms = const [],
    this.difficulty = WordDifficulty.intermediate,
    this.audioUrl,
    this.isPublished = true,
  });

  final String id;
  final String word;
  final String normalizedWord;
  final String partOfSpeech;
  final String definition;
  final String? phonetic;
  final List<String> examples;
  final List<String> synonyms;
  final List<String> antonyms;
  final WordDifficulty difficulty;
  final String? audioUrl;
  final bool isPublished;

  factory VocabularyWord.fromMap(String id, Map<String, Object?> map) {
    final rawWord = (map['word'] as String? ?? '').trim();
    final rawNormalized = (map['normalizedWord'] as String? ?? rawWord)
        .trim()
        .toLowerCase();

    return VocabularyWord(
      id: id,
      word: rawWord,
      normalizedWord: rawNormalized,
      partOfSpeech: (map['partOfSpeech'] as String? ?? '').trim(),
      definition: (map['definition'] as String? ?? '').trim(),
      phonetic: _optionalTrimmed(map['phonetic'] as String?),
      examples: _stringList(map['examples']),
      synonyms: _stringList(map['synonyms']),
      antonyms: _stringList(map['antonyms']),
      difficulty: WordDifficulty.fromKey(map['difficulty'] as String?),
      audioUrl: _optionalTrimmed(map['audioUrl'] as String?),
      isPublished: map['isPublished'] as bool? ?? false,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'word': word,
      'normalizedWord': normalizedWord,
      'partOfSpeech': partOfSpeech,
      'definition': definition,
      'phonetic': phonetic,
      'examples': examples,
      'synonyms': synonyms,
      'antonyms': antonyms,
      'difficulty': difficulty.name,
      'audioUrl': audioUrl,
      'isPublished': isPublished,
    };
  }

  static String? _optionalTrimmed(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static List<String> _stringList(Object? value) {
    if (value is! List) return const [];
    return List<String>.unmodifiable(
      value
          .whereType<String>()
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty),
    );
  }
}
