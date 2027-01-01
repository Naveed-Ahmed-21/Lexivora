import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/app/theme/app_theme.dart';
import 'package:lexivora/features/vocabulary/application/vocabulary_providers.dart';
import 'package:lexivora/features/vocabulary/data/local_vocabulary_repository.dart';
import 'package:lexivora/features/vocabulary/domain/vocabulary_word.dart';
import 'package:lexivora/features/vocabulary/domain/word_pronunciation.dart';
import 'package:lexivora/features/vocabulary/presentation/widgets/pronunciation_display.dart';
import 'package:lexivora/features/vocabulary/presentation/widgets/word_card.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

void main() {
  group('Vocabulary pronunciation coverage & integrity', () {
    test('attaches verified IPA and learner-friendly respellings across the 1,000-word library', () async {
      final repo = LocalVocabularyRepository(
        preferencesService: FakePreferencesService(),
      );
      final words = await repo.getAllPublishedWords();
      expect(words.length, 1000);

      final withIpa = words.where((w) => w.pronunciation?.hasIpa == true);
      final withResp = words.where(
        (w) => w.pronunciation?.hasLearnerFriendly == true,
      );
      final needsReview =
          words
              .where((w) => w.pronunciation?.needsReview == true)
              .map((w) => w.word)
              .toList()
            ..sort();

      expect(withIpa.length, 998);
      expect(withResp.length, 998);
      expect(needsReview, ['compendious', 'facetiousness']);

      for (final word in withIpa) {
        final ipa = word.pronunciation!.ipa!;
        expect(ipa.startsWith('/'), isTrue, reason: '${word.word}: $ipa');
        expect(ipa.endsWith('/'), isTrue, reason: '${word.word}: $ipa');
        expect(ipa.length, greaterThan(2), reason: '${word.word}: $ipa');
        expect(word.displayPhonetic, isNotNull, reason: word.word);
        expect(word.displayPhonetic!.trim(), isNotEmpty, reason: word.word);
      }

      // Preserve existing hand-reviewed respellings verbatim.
      final articulate = words.firstWhere((w) => w.id == 'word_001');
      expect(articulate.displayPhonetic, 'ar-TIK-yuh-layt');
      expect(articulate.pronunciation?.respellingNeedsReview, isFalse);
    });

    test('VocabularyWord serialization stays backward compatible and rejects invalid pronunciation maps', () {
      final legacy = VocabularyWord.fromMap('legacy_1', {
        'word': 'test',
        'partOfSpeech': 'noun',
        'definition': 'A check.',
        'phonetic': 'TEST',
        'isPublished': true,
      });
      expect(legacy.pronunciation, isNull);
      expect(legacy.displayPhonetic, 'TEST');

      expect(WordPronunciation.tryFromMap(null), isNull);
      expect(WordPronunciation.tryFromMap('invalid'), isNull);
      expect(WordPronunciation.tryFromMap({'ipa': '   '}), isNull);

      final roundTrip = VocabularyWord.fromMap(
        'rt_1',
        legacy
            .copyWith(
              pronunciation: const WordPronunciation(
                ipa: '/tɛst/',
                ipaAlternative: '/tɛst/',
                learnerFriendly: 'TEST',
                locale: 'en-US',
              ),
            )
            .toMap(),
      );
      expect(roundTrip.pronunciation?.ipa, '/tɛst/');
      expect(roundTrip.pronunciation?.learnerFriendly, 'TEST');
      expect(roundTrip.pronunciation?.locale, 'en-US');
    });
  });

  group('TTS pronunciation playback safety', () {
    test('speaks actual target word and stops previous word before starting a new one', () async {
      final tts = FakeTtsService();
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(
            FakePreferencesService(),
          ),
          ttsServiceProvider.overrideWithValue(tts),
        ],
      );
      addTearDown(container.dispose);

      const wordA = VocabularyWord(
        id: 'word_001',
        word: 'articulate',
        normalizedWord: 'articulate',
        partOfSpeech: 'verb',
        definition: 'To express clearly.',
        phonetic: 'ar-TIK-yuh-layt',
        pronunciation: WordPronunciation(
          ipa: '/ɑɹˈtɪkjəˌɫeɪt/',
          learnerFriendly: 'ar-TIK-yuh-layt',
        ),
      );
      const wordB = VocabularyWord(
        id: 'word_002',
        word: 'concise',
        normalizedWord: 'concise',
        partOfSpeech: 'adjective',
        definition: 'Brief and clear.',
        phonetic: 'kun-SYSE',
      );

      final notifier = container.read(ttsPlaybackProvider.notifier);
      await notifier.toggleSpeak(wordA);
      expect(tts.spokenTexts, ['articulate']);

      await notifier.toggleSpeak(wordB);
      expect(tts.spokenTexts, ['articulate', 'concise']);
      await notifier.stop();
      expect(tts.stopCalls, greaterThanOrEqualTo(1));
      expect(container.read(ttsPlaybackProvider).status, TtsStatus.idle);
    });
  });

  group('Pronunciation UI components', () {
    testWidgets(
      'WordCard displays only learner-friendly respelling (no IPA or locale) without overflow on 360x640 / 1.3x',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        const word = VocabularyWord(
          id: 'word_001',
          word: 'articulate',
          normalizedWord: 'articulate',
          partOfSpeech: 'verb',
          definition: 'To express an idea or feeling clearly and effectively.',
          phonetic: 'ar-TIK-yuh-layt',
          pronunciation: WordPronunciation(
            ipa: '/ɑɹˈtɪkjəˌɫeɪt/',
            ipaAlternative: '/ɑɹˈtɪkjəlɪt/',
            learnerFriendly: 'ar-TIK-yuh-layt',
            locale: 'en-US',
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(
                FakePreferencesService(),
              ),
              ttsServiceProvider.overrideWithValue(FakeTtsService()),
            ],
            child: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
              child: MaterialApp(
                theme: AppTheme.light(),
                home: Scaffold(
                  body: Padding(
                    padding: const EdgeInsets.all(16),
                    child: WordCard(
                      word: word,
                      showAudioButton: true,
                      onTap: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('/ɑɹˈtɪkjəˌɫeɪt/'), findsNothing);
        expect(find.text('/ɑɹˈtɪkjəlɪt/'), findsNothing);
        expect(find.text('en-US'), findsNothing);
        expect(find.text('ar-TIK-yuh-layt'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'PronunciationDisplay hides IPA, alternatives, and locale even when provided explicitly',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(
              body: PronunciationDisplay(
                ipa: '/əˈbeɪt/',
                ipaAlternative: '/əˈbeɪt/',
                locale: 'en-US',
                learnerFriendly: 'uh-BAYT',
                showAlternative: true,
                showMissingFallback: true,
              ),
            ),
          ),
        );

        expect(find.text('uh-BAYT'), findsOneWidget);
        expect(find.text('/əˈbeɪt/'), findsNothing);
        expect(find.text('Alt: /əˈbeɪt/'), findsNothing);
        expect(find.text('en-US'), findsNothing);
      },
    );

    testWidgets(
      'PronunciationDisplay shows honest pending-review fallback when only IPA exists without respelling',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(
              body: PronunciationDisplay(
                ipa: '/əˈbeɪt/',
                locale: 'en-US',
                showMissingFallback: true,
              ),
            ),
          ),
        );

        expect(find.text('/əˈbeɪt/'), findsNothing);
        expect(find.text('en-US'), findsNothing);
        expect(find.text('Pronunciation pending review'), findsOneWidget);
      },
    );

    testWidgets(
      'PronunciationDisplay shows honest pending-review fallback when unverified',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(
              body: PronunciationDisplay(showMissingFallback: true),
            ),
          ),
        );
        expect(find.text('Pronunciation pending review'), findsOneWidget);
      },
    );
  });
}
