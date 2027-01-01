import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/core/services/preferences_service.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/features/practice/domain/matching_generator.dart';
import 'package:lexivora/features/practice/domain/quiz_generator.dart';
import 'package:lexivora/features/practice/domain/sentence_completion_generator.dart';
import 'package:lexivora/features/speaking/domain/speaking_exercise_generator.dart';
import 'package:lexivora/features/vocabulary/data/local_vocabulary_repository.dart';
import 'package:lexivora/features/vocabulary/data/local_vocabulary_seed.dart';
import 'package:lexivora/features/vocabulary/domain/daily_session.dart';
import 'package:lexivora/features/vocabulary/domain/vocabulary_search.dart';
import 'package:lexivora/features/vocabulary/domain/vocabulary_word.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Task 06C 1,000-word vocabulary library quality', () {
    test('contains exactly 1,000 words with 400 / 350 / 250 distribution', () {
      expect(kStarterVocabularyWords.length, 1000);

      final beginnerCount = kStarterVocabularyWords
          .where((w) => w.difficulty == WordDifficulty.beginner)
          .length;
      final intermediateCount = kStarterVocabularyWords
          .where((w) => w.difficulty == WordDifficulty.intermediate)
          .length;
      final advancedCount = kStarterVocabularyWords
          .where((w) => w.difficulty == WordDifficulty.advanced)
          .length;

      expect(beginnerCount, 400);
      expect(intermediateCount, 350);
      expect(advancedCount, 250);
    });

    test('preserves all original word_001 through word_300 IDs', () {
      final ids = kStarterVocabularyWords.map((w) => w.id).toSet();
      for (var i = 1; i <= 300; i++) {
        final expectedId = 'word_${i.toString().padLeft(3, '0')}';
        expect(ids, contains(expectedId), reason: 'Missing $expectedId');
      }
      for (var i = 301; i <= 1000; i++) {
        final expectedId = i < 1000
            ? 'word_${i.toString().padLeft(3, '0')}'
            : 'word_$i';
        expect(ids, contains(expectedId), reason: 'Missing $expectedId');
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

    test('validates completeness, honest phonetics, and unambiguous masking', () {
      const allowedPos = {'noun', 'verb', 'adjective', 'adverb'};

      for (final entry in kStarterVocabularyWords) {
        final numericId = int.parse(entry.id.replaceFirst('word_', ''));
        expect(entry.id.trim(), isNotEmpty);
        expect(entry.word.trim(), isNotEmpty);
        expect(entry.normalizedWord, entry.word.trim().toLowerCase());
        expect(
          allowedPos,
          contains(entry.partOfSpeech),
          reason: 'Unexpected partOfSpeech for ${entry.word}',
        );
        expect(entry.definition.trim(), isNotEmpty);

        if (numericId <= 300) {
          expect(
            entry.phonetic?.trim(),
            isNotEmpty,
            reason: 'Original entry missing phonetic for ${entry.word}',
          );
        } else if (entry.phonetic != null) {
          expect(
            entry.phonetic!.trim(),
            isNotEmpty,
            reason: 'Blank phonetic string for ${entry.word}',
          );
        }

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

    test('supports full quiz, matching, sentence, and speaking generation at every level', () {
      const quizGen = QuizGenerator();
      const matchingGen = MatchingGenerator();
      const sentenceGen = SentenceCompletionGenerator();
      const speakingGen = SpeakingExerciseGenerator();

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

        final speakingWords = speakingGen.generateWordExercises(
          words: kStarterVocabularyWords,
          preferredLevel: level,
          seedKey: 'quality_sp_w_${level.name}',
          maxCount: 10,
        );
        expect(speakingWords.length, 10);
        expect(speakingWords.map((e) => e.wordId).toSet().length, 10);
        expect(speakingWords.every((e) => e.difficulty == level), isTrue);

        final speakingSentences = speakingGen.generateSentenceExercises(
          words: kStarterVocabularyWords,
          preferredLevel: level,
          seedKey: 'quality_sp_s_${level.name}',
          maxCount: 5,
        );
        expect(speakingSentences.length, 5);
        expect(speakingSentences.every((e) => e.difficulty == level), isTrue);
      }
    });

    test('generates deterministic 10-word level-specific daily sessions across 1,000 words', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = SharedPreferencesService(
        await SharedPreferences.getInstance(),
      );
      final repo = LocalVocabularyRepository(preferencesService: prefs);
      final date = DateTime(2026, 12, 30, 9, 0);

      final beginner = await repo.getOrCreateDailySession(
        now: date,
        preferredDifficulty: WordDifficulty.beginner,
      );
      final intermediate = await repo.getOrCreateDailySession(
        now: date,
        preferredDifficulty: WordDifficulty.intermediate,
      );
      final advanced = await repo.getOrCreateDailySession(
        now: date,
        preferredDifficulty: WordDifficulty.advanced,
      );

      expect(beginner.words.length, DailySession.targetWordCount);
      expect(intermediate.words.length, DailySession.targetWordCount);
      expect(advanced.words.length, DailySession.targetWordCount);
      expect(
        beginner.words.every((w) => w.difficulty == WordDifficulty.beginner),
        isTrue,
      );
      expect(
        intermediate.words.every(
          (w) => w.difficulty == WordDifficulty.intermediate,
        ),
        isTrue,
      );
      expect(
        advanced.words.every((w) => w.difficulty == WordDifficulty.advanced),
        isTrue,
      );

      // Reloading the same day/level produces the exact same ordered words.
      final beginnerAgain = await repo.getOrCreateDailySession(
        now: date,
        preferredDifficulty: WordDifficulty.beginner,
      );
      expect(
        beginnerAgain.words.map((w) => w.id).toList(),
        beginner.words.map((w) => w.id).toList(),
      );

      // Completion persists across level switches.
      final markedWordId = beginner.words.first.id;
      await repo.toggleWordCompleted(
        dateKey: beginner.dateKey,
        wordId: markedWordId,
      );
      await repo.getOrCreateDailySession(
        now: date,
        preferredDifficulty: WordDifficulty.advanced,
      );
      final returnedBeginner = await repo.getOrCreateDailySession(
        now: date,
        preferredDifficulty: WordDifficulty.beginner,
      );
      expect(returnedBeginner.completedWordIds, contains(markedWordId));
    });

    test('supports direct search and typo-tolerant suggestions across the expanded library', () {
      for (final target in [
        'backpack',
        'bottleneck',
        'abstruse',
        'prevaricate',
      ]) {
        final direct = VocabularySearch.searchDirect(
          kStarterVocabularyWords,
          target,
        );
        expect(
          direct.first.normalizedWord,
          target,
          reason: 'Expected $target as top direct hit',
        );
      }

      final cases = <String, String>{
        'achive': 'achieve',
        'methd': 'method',
        'fortuitus': 'fortuitous',
        'gregarous': 'gregarious',
        'bckpack': 'backpack',
        'algorthm': 'algorithm',
      };
      cases.forEach((typo, expected) {
        final suggestions = VocabularySearch.suggestCorrections(
          kStarterVocabularyWords,
          typo,
        );
        expect(
          suggestions.map((w) => w.normalizedWord),
          contains(expected),
          reason: 'Expected "$typo" to suggest "$expected"',
        );
      });
    });

    test('validates synonym and antonym integrity across all 1,000 entries', () {
      for (final entry in kStarterVocabularyWords) {
        final normalizedTarget = entry.word.trim().toLowerCase();
        final seenSyns = <String>{};
        final seenAnts = <String>{};

        for (final syn in entry.synonyms) {
          final trimmed = syn.trim();
          expect(
            trimmed,
            isNotEmpty,
            reason: 'Empty synonym on ${entry.id} (${entry.word})',
          );
          expect(
            syn,
            trimmed,
            reason: 'Un-trimmed synonym "$syn" on ${entry.id}',
          );
          final lower = trimmed.toLowerCase();
          expect(
            lower,
            isNot(normalizedTarget),
            reason: 'Word listed as its own synonym on ${entry.id}',
          );
          expect(
            seenSyns.add(lower),
            isTrue,
            reason: 'Duplicate synonym "$trimmed" on ${entry.id}',
          );
        }

        for (final ant in entry.antonyms) {
          final trimmed = ant.trim();
          expect(
            trimmed,
            isNotEmpty,
            reason: 'Empty antonym on ${entry.id} (${entry.word})',
          );
          expect(
            ant,
            trimmed,
            reason: 'Un-trimmed antonym "$ant" on ${entry.id}',
          );
          final lower = trimmed.toLowerCase();
          expect(
            lower,
            isNot(normalizedTarget),
            reason: 'Word listed as its own antonym on ${entry.id}',
          );
          expect(
            seenAnts.add(lower),
            isTrue,
            reason: 'Duplicate antonym "$trimmed" on ${entry.id}',
          );
        }

        final overlap = seenSyns.intersection(seenAnts);
        expect(
          overlap,
          isEmpty,
          reason:
              'Contradictory syn/ant overlap $overlap on ${entry.id} (${entry.word})',
        );
      }
    });

    test(
      'VocabularyWord.fromMap ignores invalid list item types and blanks',
      () {
        final parsed = VocabularyWord.fromMap('word_test', {
          'word': '  sample  ',
          'partOfSpeech': 'noun',
          'definition': 'A small part representing the whole.',
          'examples': ['Show a sample first.', 42, '   ', null],
          'synonyms': ['example', '  ', 99],
          'antonyms': 'not-a-list',
          'difficulty': 'beginner',
          'isPublished': true,
        });

        expect(parsed.word, 'sample');
        expect(parsed.normalizedWord, 'sample');
        expect(parsed.examples, ['Show a sample first.']);
        expect(parsed.synonyms, ['example']);
        expect(parsed.antonyms, isEmpty);
      },
    );
  });
}
