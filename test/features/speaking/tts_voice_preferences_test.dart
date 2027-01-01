import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:lexivora/app/app.dart';
import 'package:lexivora/app/theme/app_spacing.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/core/services/english_accent.dart';
import 'package:lexivora/core/services/tts_service.dart';
import 'package:lexivora/core/services/tts_voice_option.dart';
import 'package:lexivora/features/speaking/application/accent_controller.dart';
import 'package:lexivora/features/speaking/application/tts_voice_controller.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

class _StubVoiceFlutterTts extends Fake implements FlutterTts {
  _StubVoiceFlutterTts({this.rawVoices = const []});

  List<Object?> rawVoices;
  final List<String> languages = const ['en-IN', 'en-US'];
  final List<Map<String, String>> setVoiceCalls = [];
  final List<String> speakCalls = [];
  int stopCalls = 0;
  Object? setVoiceError;
  Completer<dynamic>? nextSpeakCompleter;

  @override
  void setStartHandler(VoidCallback callback) {}

  @override
  void setCompletionHandler(VoidCallback callback) {}

  @override
  void setCancelHandler(VoidCallback callback) {}

  @override
  Future<dynamic> get getLanguages async => languages;

  @override
  Future<dynamic> get getVoices async => rawVoices;

  @override
  Future<dynamic> setSpeechRate(double rate) async => 1;

  @override
  Future<dynamic> setPitch(double pitch) async => 1;

  @override
  Future<dynamic> awaitSpeakCompletion(bool awaitCompletion) async => 1;

  @override
  void setErrorHandler(ErrorHandler? handler) {}

  @override
  Future<dynamic> setLanguage(String language) async => 1;

  @override
  Future<dynamic> setVoice(Map<String, String> voice) async {
    if (setVoiceError != null) throw setVoiceError!;
    setVoiceCalls.add(Map<String, String>.from(voice));
    return 1;
  }

  @override
  Future<dynamic> speak(String text, {bool focus = false}) async {
    speakCalls.add(text);
    final pending = nextSpeakCompleter;
    if (pending != null) {
      nextSpeakCompleter = null;
      return pending.future;
    }
    return 1;
  }

  @override
  Future<dynamic> stop() async {
    stopCalls++;
    return 1;
  }
}

void main() {
  group('TtsVoiceCurator', () {
    test('curates up to 3 diverse English voices prioritizing target locale and local engines', () {
      final raw = [
        {'name': 'fr-fr-x-fra-local', 'locale': 'fr-FR'},
        {'name': 'en-us-x-sfg-local', 'locale': 'en-US'},
        {'name': 'en-in-x-ene-network', 'locale': 'en_IN'},
        {'name': 'en-in-x-ina-local', 'locale': 'en-IN'},
        {'name': 'en-in-x-inb-local', 'locale': 'en-IN'},
        {'name': 'en-in-x-inc-local', 'locale': 'en-IN'},
        {'name': 'en-in-x-ina-local', 'locale': 'en-in'}, // duplicate
        {'name': 'en-in-x-ind-local', 'locale': 'en-IN'},
        {'name': '', 'locale': 'en-IN'}, // invalid
      ];

      final options = TtsVoiceCurator.selectOptions(
        rawVoices: raw,
        targetLocaleTag: 'en-IN',
      );

      expect(options, hasLength(3));
      expect(options.every((v) => v.normalizedLocale == 'en-IN'), isTrue);
      expect(options.first.name, 'en-in-x-ina-local');
      expect(options.first.engineIdentifier, contains('on-device'));
      expect(options.map((v) => v.name).toSet().length, 3);
      // Honest labels: never fabricate gender or studio quality.
      for (final option in options) {
        final lower = option.displayLabel.toLowerCase();
        expect(lower, isNot(contains('male')));
        expect(lower, isNot(contains('female')));
        expect(lower, isNot(contains('studio')));
      }
    });

    test(
      'falls back to other English voices only when target accent is absent',
      () {
        final raw = [
          {'name': 'en-us-x-sfg-local', 'locale': 'en-US'},
          {'name': 'en-gb-x-gba-local', 'locale': 'en-GB'},
        ];

        final options = TtsVoiceCurator.selectOptions(
          rawVoices: raw,
          targetLocaleTag: 'en-IN',
        );

        expect(options, hasLength(2));
        expect(
          options.map((v) => v.normalizedLocale),
          containsAll(['en-US', 'en-GB']),
        );
      },
    );

    test(
      'resolveEffective reports fallback honestly when saved voice disappears',
      () {
        const options = [
          TtsVoiceOption(
            name: 'en-in-x-ina-local',
            locale: 'en-IN',
            displayLabel: 'Voice 1 — Primary (en-IN)',
            engineIdentifier: 'en-in-x-ina-local (on-device)',
          ),
          TtsVoiceOption(
            name: 'en-in-x-inb-local',
            locale: 'en-IN',
            displayLabel: 'Voice 2 — Alternate (en-IN)',
            engineIdentifier: 'en-in-x-inb-local (on-device)',
          ),
        ];

        final exact = TtsVoiceCurator.resolveEffective(
          options: options,
          savedName: 'en-in-x-inb-local',
          savedLocale: 'en_IN',
        );
        expect(exact.effective, options[1]);
        expect(exact.usedFallback, isFalse);

        final fallback = TtsVoiceCurator.resolveEffective(
          options: options,
          savedName: 'removed-voice',
          savedLocale: 'en-IN',
        );
        expect(fallback.effective, options.first);
        expect(fallback.usedFallback, isTrue);

        final emptyWithSaved = TtsVoiceCurator.resolveEffective(
          options: const [],
          savedName: 'removed-voice',
          savedLocale: 'en-IN',
        );
        expect(emptyWithSaved.effective, isNull);
        expect(emptyWithSaved.usedFallback, isTrue);
      },
    );
  });

  group('FlutterTtsService voice enumeration and preview', () {
    test(
      'applies selected voice and restores prior voice after preview',
      () async {
        final stub = _StubVoiceFlutterTts(
          rawVoices: [
            {'name': 'en-in-x-ina-local', 'locale': 'en-IN'},
            {'name': 'en-in-x-inb-local', 'locale': 'en-IN'},
          ],
        );
        final service = FlutterTtsService(
          tts: stub,
          initialPreferredLocale: 'en-IN',
        );

        final voices = await service.getAvailableEnglishVoices(
          localeTag: 'en-IN',
        );
        expect(voices, hasLength(2));

        await service.setPreferredVoice(voices[0]);
        await service.speak('hello');
        expect(stub.setVoiceCalls.last['name'], voices[0].name);
        expect(service.activeVoice, voices[0]);

        await service.previewVoice(voices[1]);
        expect(stub.speakCalls.last, TtsVoiceCurator.previewSentence);
        // Restored after preview completes so saved preference stays active.
        expect(service.activeVoice, voices[0]);
      },
    );

    test('concurrent selectVoice during preview is not overwritten when preview exits', () async {
      final stub = _StubVoiceFlutterTts(
        rawVoices: [
          {'name': 'en-in-x-ina-local', 'locale': 'en-IN'},
          {'name': 'en-in-x-inb-local', 'locale': 'en-IN'},
        ],
      );
      final service = FlutterTtsService(
        tts: stub,
        initialPreferredLocale: 'en-IN',
      );
      final voices = await service.getAvailableEnglishVoices(
        localeTag: 'en-IN',
      );
      await service.setPreferredVoice(voices[0]);

      final completer = Completer<dynamic>();
      stub.nextSpeakCompleter = completer;

      final previewFuture = service.previewVoice(voices[1]);
      await Future<void>.delayed(Duration.zero);
      await service.setPreferredVoice(voices[1]);
      completer.complete(1);
      await previewFuture;

      expect(service.activeVoice, voices[1]);
    });

    test(
      'previewVoice wraps PlatformException as SpeechPlaybackFailure',
      () async {
        final stub = _StubVoiceFlutterTts(
          rawVoices: [
            {'name': 'en-in-x-ina-local', 'locale': 'en-IN'},
          ],
        )..setVoiceError = PlatformException(code: 'tts_error');

        final service = FlutterTtsService(
          tts: stub,
          initialPreferredLocale: 'en-IN',
        );
        final voices = await service.getAvailableEnglishVoices(
          localeTag: 'en-IN',
        );

        await expectLater(
          service.previewVoice(voices.first),
          throwsA(isA<SpeechPlaybackFailure>()),
        );
      },
    );
  });

  group('TtsVoiceSelectionNotifier', () {
    const inVoices = [
      TtsVoiceOption(
        name: 'en-in-x-ina-local',
        locale: 'en-IN',
        displayLabel: 'Voice 1 — Primary (en-IN)',
        engineIdentifier: 'en-in-x-ina-local (on-device)',
      ),
      TtsVoiceOption(
        name: 'en-in-x-inb-local',
        locale: 'en-IN',
        displayLabel: 'Voice 2 — Alternate (en-IN)',
        engineIdentifier: 'en-in-x-inb-local (on-device)',
      ),
    ];
    const usVoices = [
      TtsVoiceOption(
        name: 'en-us-x-sfg-local',
        locale: 'en-US',
        displayLabel: 'Voice 1 — Primary (en-US)',
        engineIdentifier: 'en-us-x-sfg-local (on-device)',
      ),
    ];

    test(
      'persists selection and reports fallback when accent changes',
      () async {
        final prefs = FakePreferencesService()..preferredAccentLocale = 'en-IN';
        final tts = FakeTtsService(
          availableAccents: const [
            EnglishAccent.india,
            EnglishAccent.unitedStates,
          ],
          availableVoices: [...inVoices, ...usVoices],
        );
        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(prefs),
            ttsServiceProvider.overrideWithValue(tts),
          ],
        );
        addTearDown(container.dispose);

        final initial = await container.read(ttsVoiceSelectionProvider.future);
        expect(initial.options, hasLength(2));
        expect(initial.effectiveVoice, inVoices[0]);

        await container
            .read(ttsVoiceSelectionProvider.notifier)
            .selectVoice(inVoices[1]);
        expect(prefs.preferredTtsVoiceName, 'en-in-x-inb-local');
        expect(prefs.preferredTtsVoiceLocale, 'en-IN');
        expect(tts.activeVoice, inVoices[1]);

        // Changing accent triggers voice reload with honest fallback banner state.
        await container
            .read(accentSelectionProvider.notifier)
            .selectAccent(EnglishAccent.unitedStates);
        final afterSwitch = await container.read(
          ttsVoiceSelectionProvider.future,
        );
        expect(afterSwitch.options, [usVoices.first]);
        expect(afterSwitch.effectiveVoice, usVoices.first);
        expect(afterSwitch.usedFallback, isTrue);
      },
    );
  });

  group('AccentSelectionScreen Speaking Voice UI', () {
    testWidgets(
      'displays curated voices, fallback notice, preview toggle, and selection at 360x640 / 1.3x',
      (tester) async {
        const size = Size(360, 640);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        const voices = [
          TtsVoiceOption(
            name: 'en-in-x-ina-local',
            locale: 'en-IN',
            displayLabel: 'Voice 1 — Primary (en-IN)',
            engineIdentifier: 'en-in-x-ina-local (on-device)',
          ),
          TtsVoiceOption(
            name: 'en-in-x-inb-local',
            locale: 'en-IN',
            displayLabel: 'Voice 2 — Alternate (en-IN)',
            engineIdentifier: 'en-in-x-inb-local (on-device)',
          ),
          TtsVoiceOption(
            name: 'en-in-x-inc-network',
            locale: 'en-IN',
            displayLabel: 'Voice 3 — Option 3 (en-IN)',
            engineIdentifier: 'en-in-x-inc-network (network)',
          ),
        ];

        final prefs = FakePreferencesService(hasCompletedOnboarding: true)
          ..preferredAccentLocale = 'en-IN'
          ..preferredTtsVoiceName = 'removed-old-voice'
          ..preferredTtsVoiceLocale = 'en-IN';
        final tts = FakeTtsService(
          availableAccents: const [
            EnglishAccent.india,
            EnglishAccent.unitedStates,
          ],
          availableVoices: voices,
        );
        final speech = FakeSpeechRecognitionService();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(prefs),
              ttsServiceProvider.overrideWithValue(tts),
              speechRecognitionServiceProvider.overrideWithValue(speech),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 31, 10)),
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
          find.text('Speaking Voice'),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        expect(find.text('Speaking Voice'), findsOneWidget);
        expect(
          find.textContaining('previously saved voice (removed-old-voice)'),
          findsOneWidget,
        );

        await tester.scrollUntilVisible(
          find.text('Voice 2 — Alternate (en-IN)'),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Voice 2 — Alternate (en-IN)'));
        await tester.tap(find.text('Voice 2 — Alternate (en-IN)'));
        await tester.pumpAndSettle();

        expect(prefs.preferredTtsVoiceName, 'en-in-x-inb-local');
        expect(prefs.preferredTtsVoiceLocale, 'en-IN');
        expect(tts.activeVoice, voices[1]);

        await tester.scrollUntilVisible(
          find.text('Voice 3 — Option 3 (en-IN)'),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        final previewButtons = find.text('Preview voice');
        expect(previewButtons, findsWidgets);
        await tester.ensureVisible(previewButtons.last);
        await tester.tap(previewButtons.last);
        await tester.pumpAndSettle();

        expect(tts.previewedVoices, contains(voices[2]));
        expect(tester.takeException(), isNull);
      },
    );
  });
}
