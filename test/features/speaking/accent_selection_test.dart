import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/app/app.dart';
import 'package:lexivora/app/theme/app_spacing.dart';
import 'package:lexivora/core/services/english_accent.dart';
import 'package:lexivora/features/speaking/application/accent_controller.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

void main() {
  group('EnglishAccent detection & fallback', () {
    test(
      'detects target locales across platform formats and ignores others',
      () {
        final detected = EnglishAccent.detectAvailable([
          'fr-FR',
          'en_GB',
          'en-in-x-ind-local',
          'en-AU',
        ]);

        expect(detected, [EnglishAccent.india, EnglishAccent.unitedKingdom]);
      },
    );

    test(
      'resolves preferred when available and falls back deterministically',
      () {
        // Exact match.
        final exact = EnglishAccent.resolveEffective(
          preferred: EnglishAccent.india,
          available: [EnglishAccent.india, EnglishAccent.unitedStates],
        );
        expect(exact.effectiveAccent, EnglishAccent.india);
        expect(exact.usedFallback, isFalse);

        // Unavailable preferred falls back to en-US first.
        final fallbackUs = EnglishAccent.resolveEffective(
          preferred: EnglishAccent.india,
          available: [EnglishAccent.unitedKingdom, EnglishAccent.unitedStates],
        );
        expect(fallbackUs.effectiveAccent, EnglishAccent.unitedStates);
        expect(fallbackUs.usedFallback, isTrue);

        // Without en-US, falls back to en-GB then en-IN.
        final fallbackGb = EnglishAccent.resolveEffective(
          preferred: EnglishAccent.india,
          available: [EnglishAccent.unitedKingdom],
        );
        expect(fallbackGb.effectiveAccent, EnglishAccent.unitedKingdom);
        expect(fallbackGb.usedFallback, isTrue);

        // No installed target accents -> system default (null).
        final fallbackNone = EnglishAccent.resolveEffective(
          preferred: EnglishAccent.unitedKingdom,
          available: const [],
        );
        expect(fallbackNone.effectiveAccent, isNull);
        expect(fallbackNone.usedFallback, isTrue);
      },
    );
  });

  group('AccentSelectionNotifier', () {
    test('loads persisted preference, applies to TTS, and updates live without restart', () async {
      final prefs = FakePreferencesService()
        ..preferredAccentLocale = EnglishAccent.india.localeTag;
      final tts = FakeTtsService(
        availableAccents: const [
          EnglishAccent.india,
          EnglishAccent.unitedKingdom,
        ],
      );
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          ttsServiceProvider.overrideWithValue(tts),
        ],
      );
      addTearDown(container.dispose);

      final initial = await container.read(accentSelectionProvider.future);
      expect(initial.preferredAccent, EnglishAccent.india);
      expect(initial.effectiveAccent, EnglishAccent.india);
      expect(initial.usedFallback, isFalse);
      expect(tts.activeLocale, 'en-IN');

      // Refuses unavailable accent (en-US is absent in this fake).
      final rejected = await container
          .read(accentSelectionProvider.notifier)
          .selectAccent(EnglishAccent.unitedStates);
      expect(rejected, isFalse);
      expect(prefs.preferredAccentLocale, 'en-IN');
      expect(tts.activeLocale, 'en-IN');

      // Switches live to available accent (en-GB).
      final accepted = await container
          .read(accentSelectionProvider.notifier)
          .selectAccent(EnglishAccent.unitedKingdom);
      expect(accepted, isTrue);
      expect(prefs.preferredAccentLocale, 'en-GB');
      expect(tts.activeLocale, 'en-GB');
    });

    test(
      'falls back cleanly when saved accent is unavailable on device',
      () async {
        final prefs = FakePreferencesService()
          ..preferredAccentLocale = EnglishAccent.india.localeTag;
        final tts = FakeTtsService(
          availableAccents: const [EnglishAccent.unitedStates],
        );
        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(prefs),
            ttsServiceProvider.overrideWithValue(tts),
          ],
        );
        addTearDown(container.dispose);

        final state = await container.read(accentSelectionProvider.future);
        expect(state.preferredAccent, EnglishAccent.india);
        expect(state.effectiveAccent, EnglishAccent.unitedStates);
        expect(state.usedFallback, isTrue);
        expect(tts.activeLocale, 'en-US');
      },
    );

    test(
      'reports system default honestly when no target accents detected',
      () async {
        final prefs = FakePreferencesService();
        final tts = FakeTtsService(availableAccents: const []);
        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(prefs),
            ttsServiceProvider.overrideWithValue(tts),
          ],
        );
        addTearDown(container.dispose);

        final state = await container.read(accentSelectionProvider.future);
        expect(state.availableAccents, isEmpty);
        expect(state.effectiveAccent, isNull);
        expect(state.summaryLabel, 'System default (no voices detected)');
        expect(tts.activeLocale, isNull);
      },
    );
  });

  group('AccentSelectionScreen UI', () {
    testWidgets(
      'shows unavailable accents disabled and selects available accent on 360x640 at 1.3x',
      (tester) async {
        const size = Size(360, 640);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final prefs = FakePreferencesService(hasCompletedOnboarding: true);
        final tts = FakeTtsService(
          availableAccents: const [
            EnglishAccent.india,
            EnglishAccent.unitedStates,
          ],
        );
        final speech = FakeSpeechRecognitionService();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(prefs),
              ttsServiceProvider.overrideWithValue(tts),
              speechRecognitionServiceProvider.overrideWithValue(speech),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 28, 10)),
            ],
            child: const MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: TextScaler.linear(1.3),
              ),
              child: LexivoraApp(),
            ),
          ),
        );
        await tester.pump(AppMotion.splashDelay);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Practice'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Pronunciation accent'),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pronunciation accent'));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Unavailable'),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('Unavailable'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Tapping unavailable British English must not persist or switch.
        await tester.ensureVisible(find.text('English (United Kingdom)'));
        await tester.tap(find.text('English (United Kingdom)'));
        await tester.pumpAndSettle();
        expect(prefs.preferredAccentLocale, isNull);

        // Selecting available Indian English persists and applies immediately.
        await tester.scrollUntilVisible(
          find.text('English (India)'),
          -150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.ensureVisible(find.text('English (India)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('English (India)'));
        await tester.pumpAndSettle();
        expect(prefs.preferredAccentLocale, 'en-IN');
        expect(tts.activeLocale, 'en-IN');
        expect(tester.takeException(), isNull);
      },
    );
  });
}
