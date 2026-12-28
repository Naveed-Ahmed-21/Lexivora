import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/features/practice/domain/matching_generator.dart';
import 'package:lexivora/features/practice/domain/quiz_generator.dart';
import 'package:lexivora/features/practice/domain/sentence_completion_generator.dart';
import 'package:lexivora/features/vocabulary/data/local_vocabulary_seed.dart';
import 'package:lexivora/features/vocabulary/domain/vocabulary_word.dart';

void main() {
  group('Task 04 300-word vocabulary library quality', () {
    test('contains exactly 300 words with 100 per difficulty level', () {
      expect(kStarterVocabularyWords.length, 300);

      final beginnerCount = kStarterVocabularyWords
          .where((w) => w.difficulty == WordDifficulty.beginner)
          .length;
      final intermediateCount = kStarterVocabularyWords
          .where((w) => w.difficulty == WordDifficulty.intermediate)
          .length;
      final advancedCount = kStarterVocabularyWords
          .where((w) => w.difficulty == WordDifficulty.advanced)
          .length;

      expect(beginnerCount, 100);
      expect(intermediateCount, 100);
      expect(advancedCount, 100);
    });

    test('preserves all original word_001 through word_030 IDs', () {
      final ids = kStarterVocabularyWords.map((w) => w.id).toSet();
      for (var i = 1; i <= 30; i++) {
        final expectedId = 'word_${i.toString().padLeft(3, '0')}';
        expect(ids, contains(expectedId));
      }
    });

    test(
      'enforces unique IDs, unique normalized words, and unique definitions',
      () {
        final ids = <String>{};
        final words = <String>{};
        final definitions = <String>{};

        for (final entry in kStarterVocabularyWords) {
          expect(
            ids.add(entry.id),
            isTrue,
            reason: 'Duplicate ID: ${entry.id}',
          );
          expect(
            words.add(entry.normalizedWord),
            isTrue,
            reason: 'Duplicate word: ${entry.word} (${entry.id})',
          );
          expect(
            definitions.add(entry.definition.trim().toLowerCase()),
            isTrue,
            reason: 'Duplicate definition for: ${entry.word} (${entry.id})',
          );
        }
      },
    );

    test('validates completeness and unambiguous sentence-completion masking', () {
      const allowedPos = {'noun', 'verb', 'adjective', 'adverb'};

      for (final entry in kStarterVocabularyWords) {
        expect(entry.id.trim(), isNotEmpty);
        expect(entry.word.trim(), isNotEmpty);
        expect(entry.normalizedWord, entry.word.trim().toLowerCase());
        expect(
          allowedPos,
          contains(entry.partOfSpeech),
          reason: 'Unexpected partOfSpeech for ${entry.word}',
        );
        expect(entry.definition.trim(), isNotEmpty);
        expect(
          entry.phonetic?.trim(),
          isNotEmpty,
          reason: 'Missing phonetic for ${entry.word}',
        );
        expect(
          entry.examples,
          isNotEmpty,
          reason: 'Missing example for ${entry.word}',
        );
        expect(entry.isPublished, isTrue);

        // At least one example must mask the exact target word unambiguously.
        final hasMaskableExample = entry.examples.any(
          (example) =>
              SentenceCompletionGenerator.maskTargetWord(
                sentence: example,
                targetWord: entry.word,
              ) !=
              null,
        );
        expect(
          hasMaskableExample,
          isTrue,
          reason:
              'No unambiguous maskable example for ${entry.word}: ${entry.examples}',
        );
      }
    });

    test(
      'supports full quiz, matching, and sentence generation at every level',
      () {
        const quizGen = QuizGenerator();
        const matchingGen = MatchingGenerator();
        const sentenceGen = SentenceCompletionGenerator();

        for (final level in LearningLevel.values) {
          final quiz = quizGen.generateWordToMeaningQuiz(
            words: kStarterVocabularyWords,
            seedKey: 'quality_${level.name}',
            preferredLevel: level,
            maxQuestions: 10,
          );
          expect(quiz.length, 10);

          final round = matchingGen.generateRound(
            words: kStarterVocabularyWords,
            seedKey: 'quality_match_${level.name}',
            preferredLevel: level,
            pairCount: 5,
          );
          expect(round.pairCount, 5);

          final sentences = sentenceGen.generateQuestions(
            words: kStarterVocabularyWords,
            seedKey: 'quality_sc_${level.name}',
            preferredLevel: level,
            maxQuestions: 8,
          );
          expect(sentences.length, 8);
        }
      },
    );
  });
}
