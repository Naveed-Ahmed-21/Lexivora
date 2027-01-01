import 'localized_meaning.dart';
import 'word_pronunciation.dart';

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
    this.pronunciation,
    this.examples = const [],
    this.synonyms = const [],
    this.antonyms = const [],
    this.difficulty = WordDifficulty.intermediate,
    this.audioUrl,
    this.isPublished = true,
    this.localizedMeanings = const {},
  });

  final String id;
  final String word;
  final String normalizedWord;
  final String partOfSpeech;
  final String definition;
  final String? phonetic;

  /// Optional structured IPA + learner-friendly pronunciation metadata.
  /// Remains nullable for full backward compatibility with older records.
  final WordPronunciation? pronunciation;

  final List<String> examples;
  final List<String> synonyms;
  final List<String> antonyms;
  final WordDifficulty difficulty;
  final String? audioUrl;
  final bool isPublished;

  /// Optional localized meanings keyed by lowercase BCP-47 language code
  /// (for example `'hi'`, `'ta'`). English remains canonical in [definition].
  final Map<String, LocalizedMeaning> localizedMeanings;

  /// Returns a non-empty localized meaning for [languageCode], or `null` when
  /// requesting English or when no translation is available.
  LocalizedMeaning? localizedMeaningFor(String languageCode) {
    final normalized = languageCode.trim().toLowerCase();
    if (normalized.isEmpty || normalized == 'en') return null;
    final entry = localizedMeanings[normalized];
    if (entry == null || entry.meaning.trim().isEmpty) return null;
    return entry;
  }

  /// Standard primary IPA string when verified pronunciation data is available.
  String? get ipa => pronunciation?.ipa;

  /// Best available learner-friendly respelling (prefers structured metadata,
  /// falls back cleanly to legacy [phonetic]).
  String? get displayPhonetic {
    final structured = pronunciation?.learnerFriendly?.trim();
    if (structured != null && structured.isNotEmpty) return structured;
    final legacy = phonetic?.trim();
    if (legacy != null && legacy.isNotEmpty) return legacy;
    return null;
  }

  /// Returns a copy with updated optional metadata (such as attached
  /// localized meanings or pronunciations) while keeping canonical fields
  /// intact.
  VocabularyWord copyWith({
    Map<String, LocalizedMeaning>? localizedMeanings,
    WordPronunciation? pronunciation,
  }) {
    return VocabularyWord(
      id: id,
      word: word,
      normalizedWord: normalizedWord,
      partOfSpeech: partOfSpeech,
      definition: definition,
      phonetic: phonetic,
      pronunciation: pronunciation ?? this.pronunciation,
      examples: examples,
      synonyms: synonyms,
      antonyms: antonyms,
      difficulty: difficulty,
      audioUrl: audioUrl,
      isPublished: isPublished,
      localizedMeanings: localizedMeanings ?? this.localizedMeanings,
    );
  }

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
      pronunciation: WordPronunciation.tryFromMap(map['pronunciation']),
      examples: _stringList(map['examples']),
      synonyms: _stringList(map['synonyms']),
      antonyms: _stringList(map['antonyms']),
      difficulty: WordDifficulty.fromKey(map['difficulty'] as String?),
      audioUrl: _optionalTrimmed(map['audioUrl'] as String?),
      isPublished: map['isPublished'] as bool? ?? false,
      localizedMeanings: _localizedMeaningsMap(map['localizedMeanings']),
    );
  }

  Map<String, Object?> toMap() {
    return {
      'word': word,
      'normalizedWord': normalizedWord,
      'partOfSpeech': partOfSpeech,
      'definition': definition,
      'phonetic': phonetic,
      if (pronunciation != null) 'pronunciation': pronunciation!.toMap(),
      'examples': examples,
      'synonyms': synonyms,
      'antonyms': antonyms,
      'difficulty': difficulty.name,
      'audioUrl': audioUrl,
      'isPublished': isPublished,
      if (localizedMeanings.isNotEmpty)
        'localizedMeanings': {
          for (final entry in localizedMeanings.entries)
            entry.key: entry.value.toMap(),
        },
    };
  }

  static Map<String, LocalizedMeaning> _localizedMeaningsMap(Object? value) {
    if (value is! Map) return const {};
    final parsed = <String, LocalizedMeaning>{};
    for (final entry in value.entries) {
      final item = LocalizedMeaning.tryFromMap(entry.value);
      if (item == null) continue;
      parsed.putIfAbsent(item.languageCode, () => item);
    }
    return Map<String, LocalizedMeaning>.unmodifiable(parsed);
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
