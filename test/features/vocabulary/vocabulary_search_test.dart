import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/app/app.dart';
import 'package:lexivora/app/theme/app_spacing.dart';
import 'package:lexivora/features/vocabulary/data/local_vocabulary_seed.dart';
import 'package:lexivora/features/vocabulary/domain/vocabulary_search.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

Widget _buildApp() {
  return ProviderScope(
    overrides: [
      preferencesServiceProvider.overrideWithValue(
        FakePreferencesService(
          hasCompletedOnboarding: true,
          displayName: 'Asha',
        ),
      ),
      ttsServiceProvider.overrideWithValue(FakeTtsService()),
      clockProvider.overrideWithValue(() => DateTime(2026, 12, 28, 10, 0)),
    ],
    child: const LexivoraApp(),
  );
}

void main() {
  group('VocabularySearch direct & fuzzy matching', () {
    test('ranks exact and prefix matches before definition matches', () {
      final results = VocabularySearch.searchDirect(
        kStarterVocabularyWords,
        'method',
      );
      expect(results, isNotEmpty);
      expect(results.first.normalizedWord, 'method');

      final prefix = VocabularySearch.searchDirect(
        kStarterVocabularyWords,
        'meth',
      );
      expect(prefix.any((w) => w.normalizedWord == 'method'), isTrue);
      expect(prefix.first.normalizedWord.startsWith('meth'), isTrue);
    });

    test('suggests credible corrections for reported misspellings', () {
      final expected = {
        'methd': 'method',
        'achive': 'achieve',
        'fortuitus': 'fortuitous',
        'gregarous': 'gregarious',
        'admonsh': 'admonish',
        'acheive': 'achieve', // transposition
      };

      for (final entry in expected.entries) {
        final suggestions = VocabularySearch.suggestCorrections(
          kStarterVocabularyWords,
          entry.key,
        );
        expect(
          suggestions,
          isNotEmpty,
          reason: 'Expected suggestion for "${entry.key}"',
        );
        expect(
          suggestions.first.normalizedWord,
          entry.value,
          reason: 'Expected "${entry.value}" for "${entry.key}"',
        );
      }
    });

    test('returns no suggestions for unrelated or very short queries', () {
      expect(
        VocabularySearch.suggestCorrections(
          kStarterVocabularyWords,
          'no_match_xyz',
        ),
        isEmpty,
      );
      expect(
        VocabularySearch.suggestCorrections(kStarterVocabularyWords, 'zzzzz'),
        isEmpty,
      );
      expect(
        VocabularySearch.suggestCorrections(kStarterVocabularyWords, 'ab'),
        isEmpty,
      );
      expect(
        VocabularySearch.suggestCorrections(kStarterVocabularyWords, 'x'),
        isEmpty,
      );
    });

    test('deduplicates and caps spelling suggestions', () {
      final duplicated = [
        ...kStarterVocabularyWords,
        ...kStarterVocabularyWords.take(5),
      ];
      final suggestions = VocabularySearch.suggestCorrections(
        duplicated,
        'achive',
      );
      final normalized = suggestions.map((w) => w.normalizedWord).toList();
      expect(normalized.toSet().length, normalized.length);
      expect(
        suggestions.length,
        lessThanOrEqualTo(VocabularySearch.defaultMaxSuggestions),
      );
    });
  });

  group('VocabularyListScreen layout and suggestions UI', () {
    testWidgets(
      'displays search results above the selected word definition panel and updates on tap',
      (tester) async {
        await tester.pumpWidget(_buildApp());
        await tester.pump(AppMotion.splashDelay);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Vocabulary'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), 'e');
        await tester.pumpAndSettle();

        final listFinder = find.byType(ListView);
        final panelFinder = find.byKey(const Key('selected_word_detail_panel'));
        expect(listFinder, findsOneWidget);
        expect(panelFinder, findsOneWidget);

        final listRect = tester.getRect(listFinder);
        final panelRect = tester.getRect(panelFinder);
        expect(
          listRect.bottom,
          lessThanOrEqualTo(panelRect.top + 1.0),
          reason: 'Search results must appear above the selected word detail panel.',
        );

        final matches = VocabularySearch.searchDirect(
          kStarterVocabularyWords,
          'e',
        );
        final secondRow = find.text(matches[1].word).first;
        final initialPanelText = tester
            .widgetList<Text>(
              find.descendant(of: panelFinder, matching: find.byType(Text)),
            )
            .map((t) => t.data ?? '')
            .join(' ');

        await tester.ensureVisible(secondRow);
        await tester.pumpAndSettle();
        await tester.tap(secondRow);
        await tester.pumpAndSettle();

        final updatedPanelText = tester
            .widgetList<Text>(
              find.descendant(of: panelFinder, matching: find.byType(Text)),
            )
            .map((t) => t.data ?? '')
            .join(' ');
        expect(updatedPanelText, isNot(equals(initialPanelText)));
        expect(updatedPanelText, contains(matches[1].definition));
      },
    );

    testWidgets(
      'shows "Did you mean method?" for "methd" and tapping opens entry',
      (tester) async {
        await tester.pumpWidget(_buildApp());
        await tester.pump(AppMotion.splashDelay);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Vocabulary'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), 'methd');
        await tester.pumpAndSettle();

        expect(find.text('Did you mean method?'), findsOneWidget);

        await tester.tap(find.text('Did you mean method?'));
        await tester.pumpAndSettle();

        expect(find.text('method'), findsOneWidget);
        expect(find.text('Definition'), findsOneWidget);
      },
    );

    testWidgets('stays honest with no suggestion for unrelated query', (
      tester,
    ) async {
      await tester.pumpWidget(_buildApp());
      await tester.pump(AppMotion.splashDelay);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Vocabulary'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'qqqzzzxxx');
      await tester.pumpAndSettle();

      expect(find.textContaining('Did you mean'), findsNothing);
      expect(find.text('No matching words'), findsOneWidget);
    });
  });
}
