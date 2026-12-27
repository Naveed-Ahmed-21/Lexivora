import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/core/utils/date_key.dart';
import 'package:lexivora/features/vocabulary/data/local_vocabulary_repository.dart';
import 'package:lexivora/features/vocabulary/data/local_vocabulary_seed.dart';
import 'package:lexivora/features/vocabulary/domain/daily_session.dart';
import 'package:lexivora/features/vocabulary/domain/vocabulary_word.dart';

import '../../fakes/fake_services.dart';

void main() {
  group('Starter vocabulary dataset integrity', () {
    test('contains unique IDs and valid required fields', () {
      expect(kStarterVocabularyWords.length, greaterThanOrEqualTo(20));

      final ids = kStarterVocabularyWords.map((w) => w.id).toSet();
      expect(ids.length, kStarterVocabularyWords.length);

      for (final word in kStarterVocabularyWords) {
        expect(word.word.trim(), isNotEmpty);
        expect(word.normalizedWord, word.word.trim().toLowerCase());
        expect(word.partOfSpeech.trim(), isNotEmpty);
        expect(word.definition.trim(), isNotEmpty);
        expect(word.isPublished, isTrue);
      }

      // Includes honest empty-antonym entries rather than fabricated values.
      expect(kStarterVocabularyWords.any((w) => w.antonyms.isEmpty), isTrue);
    });

    test('VocabularyWord serializes and deserializes cleanly', () {
      const word = VocabularyWord(
        id: 'word_test',
        word: 'nuance',
        normalizedWord: 'nuance',
        partOfSpeech: 'noun',
        definition: 'A subtle difference in meaning.',
        phonetic: 'NOO-ahns',
        examples: ['Notice the nuance in tone.'],
        synonyms: ['subtlety'],
        antonyms: [],
        difficulty: WordDifficulty.advanced,
      );

      final restored = VocabularyWord.fromMap(word.id, word.toMap());
      expect(restored.id, word.id);
      expect(restored.word, word.word);
      expect(restored.normalizedWord, 'nuance');
      expect(restored.antonyms, isEmpty);
      expect(restored.difficulty, WordDifficulty.advanced);
    });
  });

  group('DateKey', () {
    test('formats local date deterministically and hashes stably', () {
      final date = DateTime(2026, 12, 27, 23, 59);
      expect(DateKey.fromLocalDate(date), '2026-12-27');
      expect(DateKey.compactFromLocalDate(date), '20261227');
      expect(
        DateKey.stableHash('2026-12-27'),
        DateKey.stableHash('2026-12-27'),
      );
      expect(
        DateKey.stableHash('2026-12-27'),
        isNot(DateKey.stableHash('2026-12-28')),
      );
    });
  });

  group('LocalVocabularyRepository', () {
    test('returns 10 stable words for the same local calendar day', () async {
      final prefs = FakePreferencesService();
      final repo1 = LocalVocabularyRepository(preferencesService: prefs);
      final day = DateTime(2026, 12, 27, 9, 0);

      final first = await repo1.getOrCreateDailySession(now: day);
      expect(first.dateKey, '2026-12-27');
      expect(first.words.length, DailySession.targetWordCount);
      expect(first.words.map((w) => w.id).toSet().length, 10);

      // Simulate an app restart with a fresh repository instance on the same day.
      final repo2 = LocalVocabularyRepository(preferencesService: prefs);
      final later = await repo2.getOrCreateDailySession(
        now: DateTime(2026, 12, 27, 21, 30),
      );
      expect(
        later.words.map((w) => w.id).toList(),
        first.words.map((w) => w.id).toList(),
      );

      final nextDay = await repo2.getOrCreateDailySession(
        now: DateTime(2026, 12, 28, 8, 0),
      );
      expect(nextDay.dateKey, '2026-12-28');
      expect(nextDay.words.length, DailySession.targetWordCount);
      expect(
        nextDay.words.map((w) => w.id).toList(),
        isNot(first.words.map((w) => w.id).toList()),
      );
    });

    test(
      'searchWords matches case-insensitively and handles empty results',
      () async {
        final repo = LocalVocabularyRepository(
          preferencesService: FakePreferencesService(),
        );

        final byWord = await repo.searchWords('ARTICULATE');
        expect(byWord.map((w) => w.word), contains('articulate'));

        final bySynonym = await repo.searchWords('SUCCINCT');
        expect(
          bySynonym.map((w) => w.word),
          containsAll(['concise', 'succinct']),
        );

        final none = await repo.searchWords('zzzz_nonexistent_term');
        expect(none, isEmpty);

        final all = await repo.searchWords('   ');
        expect(all.length, kStarterVocabularyWords.length);
      },
    );

    test('toggleWordCompleted persists progress per date key', () async {
      final prefs = FakePreferencesService();
      final repo = LocalVocabularyRepository(preferencesService: prefs);
      final day = DateTime(2026, 12, 27);
      final session = await repo.getOrCreateDailySession(now: day);
      final targetId = session.words.first.id;

      final afterMark = await repo.toggleWordCompleted(
        dateKey: session.dateKey,
        wordId: targetId,
      );
      expect(afterMark, contains(targetId));

      final reloaded = await repo.getOrCreateDailySession(now: day);
      expect(reloaded.completedCount, 1);
      expect(reloaded.isWordCompleted(targetId), isTrue);

      final afterUnmark = await repo.toggleWordCompleted(
        dateKey: session.dateKey,
        wordId: targetId,
      );
      expect(afterUnmark, isNot(contains(targetId)));
    });
  });
}
