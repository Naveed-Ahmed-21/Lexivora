import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/app/theme/app_theme.dart';
import 'package:lexivora/features/practice/application/learning_level_controller.dart';
import 'package:lexivora/features/practice/application/streak_challenge_providers.dart';
import 'package:lexivora/features/practice/data/local_streak_challenge_repository.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/features/vocabulary/application/meaning_language_controller.dart';
import 'package:lexivora/features/vocabulary/application/vocabulary_providers.dart';
import 'package:lexivora/features/vocabulary/data/local_vocabulary_repository.dart';
import 'package:lexivora/features/vocabulary/data/local_vocabulary_seed.dart';
import 'package:lexivora/features/vocabulary/data/translations/hi_meanings.dart';
import 'package:lexivora/features/vocabulary/data/translations/ta_meanings.dart';
import 'package:lexivora/features/vocabulary/data/translations/vocabulary_translations.dart';
import 'package:lexivora/features/vocabulary/domain/localized_meaning.dart';
import 'package:lexivora/features/vocabulary/domain/vocabulary_search.dart';
import 'package:lexivora/features/vocabulary/domain/vocabulary_word.dart';
import 'package:lexivora/features/vocabulary/presentation/meaning_language_screen.dart';
import 'package:lexivora/features/vocabulary/presentation/widgets/localized_meaning_block.dart';
import 'package:lexivora/features/vocabulary/presentation/word_detail_screen.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

void main() {
  final devaPattern = RegExp(r'[\u0900-\u097F]');
  final tamilPattern = RegExp(r'[\u0B80-\u0BFF]');
  final asciiAlphaPattern = RegExp(r'[A-Za-z]');

  group('Task 06H Hindi & Tamil translation coverage and validation', () {
    test(
      'covers all 1,000 stable vocabulary IDs with non-empty Unicode meanings',
      () {
        expect(kStarterVocabularyWords.length, 1000);
        expect(kHindiMeanings.length, 1000);
        expect(kTamilMeanings.length, 1000);

        final enriched = attachLocalizedMeanings(kStarterVocabularyWords);
        expect(enriched.length, 1000);

        for (final word in enriched) {
          final hi = word.localizedMeaningFor('hi');
          final ta = word.localizedMeaningFor('ta');
          expect(hi, isNotNull, reason: 'Missing Hindi for ${word.id}');
          expect(ta, isNotNull, reason: 'Missing Tamil for ${word.id}');

          expect(hi!.meaning.trim(), isNotEmpty);
          expect(ta!.meaning.trim(), isNotEmpty);
          expect(
            devaPattern.hasMatch(hi.meaning),
            isTrue,
            reason: 'Expected Devanagari for ${word.id}: ${hi.meaning}',
          );
          expect(
            tamilPattern.hasMatch(ta.meaning),
            isTrue,
            reason: 'Expected Tamil script for ${word.id}: ${ta.meaning}',
          );
          expect(
            asciiAlphaPattern.hasMatch(hi.meaning),
            isFalse,
            reason:
                'Unexpected ASCII letters in Hindi ${word.id}: ${hi.meaning}',
          );
          expect(
            asciiAlphaPattern.hasMatch(ta.meaning),
            isFalse,
            reason:
                'Unexpected ASCII letters in Tamil ${word.id}: ${ta.meaning}',
          );
          expect(hi.reviewStatus, TranslationReviewStatus.needsEditorialReview);
          expect(ta.reviewStatus, TranslationReviewStatus.needsEditorialReview);

          // Canonical English remains untouched and safe fallback returns null.
          expect(word.localizedMeaningFor('en'), isNull);
          expect(word.localizedMeaningFor('xx'), isNull);
        }
      },
    );

    test(
      'preserves backward compatibility for serialized VocabularyWord maps',
      () {
        const legacyMap = <String, Object?>{
          'word': 'articulate',
          'normalizedWord': 'articulate',
          'partOfSpeech': 'verb',
          'definition': 'To express clearly.',
          'difficulty': 'intermediate',
          'isPublished': true,
        };
        final legacyWord = VocabularyWord.fromMap('word_001', legacyMap);
        expect(legacyWord.localizedMeanings, isEmpty);
        expect(legacyWord.localizedMeaningFor('hi'), isNull);

        final roundTripped = VocabularyWord.fromMap(
          'word_001',
          legacyWord
              .copyWith(
                localizedMeanings: const {
                  'hi': LocalizedMeaning(
                    languageCode: 'hi',
                    meaning: 'स्पष्ट रूप से व्यक्त करना',
                  ),
                  'ta': LocalizedMeaning(
                    languageCode: 'ta',
                    meaning: 'தெளிவாக வெளிப்படுத்துதல்',
                  ),
                },
              )
              .toMap(),
        );
        expect(
          roundTripped.localizedMeaningFor('hi')?.meaning,
          'स्पष्ट रूप से व्यक्त करना',
        );
        expect(
          roundTripped.localizedMeaningFor('ta')?.meaning,
          'தெளிவாக வெளிப்படுத்துதல்',
        );
      },
    );
  });

  group('MeaningLanguage preference & progress isolation', () {
    test('defaults to English, persists Hindi & Tamil across restart, and leaves progress untouched', () async {
      final prefs = FakePreferencesService();
      final fixedNow = DateTime(2026, 12, 30, 10, 0);
      final streakRepo = LocalStreakChallengeRepository(
        preferencesService: prefs,
      );
      await streakRepo.recordQualifyingDate(fixedNow);
      await streakRepo.completeChallengeDayIfQualified(
        activityDate: fixedNow,
        completedWordCount: 10,
      );
      await prefs.saveLearningLevelKey('advanced');

      final c1 = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(() => fixedNow),
        ],
      );
      addTearDown(c1.dispose);

      expect(c1.read(meaningLanguageProvider), MeaningLanguage.english);
      await c1
          .read(meaningLanguageProvider.notifier)
          .selectLanguage(MeaningLanguage.hindi);
      expect(c1.read(meaningLanguageProvider), MeaningLanguage.hindi);

      // Progress, streak, challenge, and level remain untouched.
      expect(c1.read(effectiveStreakProvider).currentStreak, 1);
      expect(c1.read(thirtyDayChallengeProvider).completedCount, 1);
      expect(c1.read(learningLevelProvider).level, LearningLevel.advanced);

      // Simulated restart restores Hindi.
      final c2 = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(() => fixedNow),
        ],
      );
      addTearDown(c2.dispose);
      expect(c2.read(meaningLanguageProvider), MeaningLanguage.hindi);

      await c2
          .read(meaningLanguageProvider.notifier)
          .selectLanguage(MeaningLanguage.tamil);

      final c3 = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(() => fixedNow),
        ],
      );
      addTearDown(c3.dispose);
      expect(c3.read(meaningLanguageProvider), MeaningLanguage.tamil);
    });
  });

  group('Unicode-safe multilingual search', () {
    test('matches Hindi and Tamil meanings without duplicates and skips English fuzzy matching on non-Latin scripts', () async {
      final repo = LocalVocabularyRepository(
        preferencesService: FakePreferencesService(),
      );
      final all = await repo.getAllPublishedWords();

      final hiQuery = kHindiMeanings['word_501']!; // सीखना (learn)
      final hiResults = VocabularySearch.searchDirect(all, hiQuery);
      expect(hiResults.map((w) => w.id), contains('word_501'));
      expect(hiResults.map((w) => w.id).toSet().length, hiResults.length);

      final taQuery = kTamilMeanings['word_501']!; // கற்றுக்கொள்ளுதல் (learn)
      final taResults = VocabularySearch.searchDirect(all, taQuery);
      expect(taResults.map((w) => w.id), contains('word_501'));
      expect(taResults.map((w) => w.id).toSet().length, taResults.length);

      // English fuzzy suggestions must NOT run on Devanagari or Tamil input.
      expect(VocabularySearch.suggestCorrections(all, 'सीख'), isEmpty);
      expect(VocabularySearch.suggestCorrections(all, 'கற்று'), isEmpty);

      // Existing English typo suggestions continue to work.
      expect(
        VocabularySearch.suggestCorrections(
          all,
          'achive',
        ).map((w) => w.normalizedWord),
        contains('achieve'),
      );
    });
  });

  group('Multilingual UI rendering', () {
    testWidgets(
      'MeaningLanguageScreen switches languages cleanly on 360x640 at 1.3x',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final prefs = FakePreferencesService();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [preferencesServiceProvider.overrideWithValue(prefs)],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(360, 640),
                  textScaler: TextScaler.linear(1.3),
                ),
                child: MeaningLanguageScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Hindi'), findsOneWidget);
        expect(find.text('Tamil'), findsOneWidget);
        expect(find.text('हिन्दी'), findsOneWidget);
        expect(find.text('தமிழ்'), findsOneWidget);

        await tester.tap(find.text('Hindi'));
        await tester.pumpAndSettle();
        expect(prefs.getMeaningLanguageCode(), 'hi');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'WordDetailScreen displays selected Hindi and Tamil meaning alongside canonical English definition',
      (tester) async {
        final prefs = FakePreferencesService();
        await prefs.saveMeaningLanguageCode('ta');
        final repo = LocalVocabularyRepository(preferencesService: prefs);
        final expectedTa = kTamilMeanings['word_001']!;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(prefs),
              vocabularyRepositoryProvider.overrideWithValue(repo),
              ttsServiceProvider.overrideWithValue(FakeTtsService()),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const WordDetailScreen(wordId: 'word_001'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('articulate'), findsOneWidget);
        expect(find.text('TA'), findsOneWidget);
        expect(find.text(expectedTa), findsOneWidget);
        expect(find.byType(LocalizedMeaningBlock), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
