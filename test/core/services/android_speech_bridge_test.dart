import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/app/app.dart';
import 'package:lexivora/app/theme/app_spacing.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/core/services/android_speech_recognizer_client.dart';
import 'package:lexivora/core/services/speech_recognition_service.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(AndroidSpeechRecognizerClient.channelName);

  group('AndroidSpeechRecognizerClient & native bridge', () {
    late List<MethodCall> calls;
    late bool hasPermissionResponse;
    late bool requestPermissionResponse;
    late bool isAvailableResponse;
    late Object? startError;
    late Object? hasPermissionError;

    Future<void> emitNative(String method, Map<String, Object?> args) async {
      final codec = const StandardMethodCodec();
      final data = codec.encodeMethodCall(MethodCall(method, args));
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(channel.name, data, (_) {});
    }

    setUp(() {
      calls = [];
      hasPermissionResponse = true;
      requestPermissionResponse = true;
      isAvailableResponse = true;
      startError = null;
      hasPermissionError = null;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            switch (call.method) {
              case 'hasPermission':
                if (hasPermissionError != null) throw hasPermissionError!;
                return hasPermissionResponse;
              case 'requestPermission':
                return requestPermissionResponse;
              case 'isAvailable':
                return isAvailableResponse;
              case 'startListening':
                if (startError != null) throw startError!;
                return true;
              case 'stopListening':
                return true;
              case 'cancelListening':
                return true;
              default:
                return null;
            }
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('runs repeated consecutive sessions with unique sessionIds', () async {
      final service = DeviceSpeechRecognitionService(
        useAndroidNativeBridge: true,
        androidClient: AndroidSpeechRecognizerClient(channel: channel),
        restartCooldown: Duration.zero,
        doneErrorGraceWindow: Duration.zero,
      );

      final seenSessionIds = <int>[];
      for (var attempt = 1; attempt <= 5; attempt++) {
        final transcripts = <String>[];
        final statuses = <SpeechRecognitionStatus>[];
        final errors = <SpeechRecognitionErrorEvent>[];

        await service.startListening(
          onResult: (e) {
            if (e.isFinal) transcripts.add(e.recognizedWords);
          },
          onError: errors.add,
          onStatus: statuses.add,
          localeId: 'en-IN',
        );

        final startCall = calls.lastWhere((c) => c.method == 'startListening');
        final sid = (startCall.arguments as Map)['sessionId'] as int;
        seenSessionIds.add(sid);

        await emitNative('onStatus', {'sessionId': sid, 'status': 'listening'});
        expect(service.isListening, isTrue);

        await emitNative('onResult', {
          'sessionId': sid,
          'recognizedWords': 'word $attempt',
          'isFinal': false,
        });
        await emitNative('onResult', {
          'sessionId': sid,
          'recognizedWords': 'word $attempt',
          'isFinal': true,
        });
        await emitNative('onStatus', {'sessionId': sid, 'status': 'done'});

        expect(service.isListening, isFalse);
        expect(transcripts, ['word $attempt']);
        expect(errors, isEmpty);
        expect(statuses, [
          SpeechRecognitionStatus.listening,
          SpeechRecognitionStatus.done,
        ]);
      }

      expect(seenSessionIds.toSet().length, 5);
    });

    test('surfaces real Android error emitted before done and recovers on retry', () async {
      final service = DeviceSpeechRecognitionService(
        useAndroidNativeBridge: true,
        androidClient: AndroidSpeechRecognizerClient(channel: channel),
      );

      final errors1 = <SpeechRecognitionErrorEvent>[];
      final statuses1 = <SpeechRecognitionStatus>[];
      await service.startListening(
        onResult: (_) {},
        onError: errors1.add,
        onStatus: statuses1.add,
      );

      final sid1 =
          (calls.lastWhere((c) => c.method == 'startListening').arguments
                  as Map)['sessionId']
              as int;

      // Native bridge emits onError BEFORE done so errors are never swallowed.
      await emitNative('onError', {
        'sessionId': sid1,
        'errorMsg': 'error_busy',
        'permanent': true,
      });
      await emitNative('onStatus', {'sessionId': sid1, 'status': 'done'});

      expect(errors1, hasLength(1));
      expect(errors1.first.kind, SpeechRecognitionErrorKind.interrupted);
      expect(errors1.first.message, contains('previous attempt'));
      expect(statuses1, isEmpty);
      expect(service.isListening, isFalse);

      // Retry immediately succeeds cleanly.
      final results2 = <String>[];
      await service.startListening(
        onResult: (e) {
          if (e.isFinal) results2.add(e.recognizedWords);
        },
        onError: (_) {},
        onStatus: (_) {},
      );
      final sid2 =
          (calls.lastWhere((c) => c.method == 'startListening').arguments
                  as Map)['sessionId']
              as int;
      expect(sid2, greaterThan(sid1));

      await emitNative('onResult', {
        'sessionId': sid2,
        'recognizedWords': 'clarity',
        'isFinal': true,
      });
      expect(results2, ['clarity']);
    });

    test('ignores stale sessionId callbacks across restarts', () async {
      final service = DeviceSpeechRecognitionService(
        useAndroidNativeBridge: true,
        androidClient: AndroidSpeechRecognizerClient(channel: channel),
      );

      await service.startListening(
        onResult: (_) {},
        onError: (_) {},
        onStatus: (_) {},
      );
      final sid1 =
          (calls.lastWhere((c) => c.method == 'startListening').arguments
                  as Map)['sessionId']
              as int;

      final results2 = <String>[];
      final errors2 = <SpeechRecognitionErrorEvent>[];
      final statuses2 = <SpeechRecognitionStatus>[];
      await service.startListening(
        onResult: (e) => results2.add(e.recognizedWords),
        onError: errors2.add,
        onStatus: statuses2.add,
      );
      final sid2 =
          (calls.lastWhere((c) => c.method == 'startListening').arguments
                  as Map)['sessionId']
              as int;

      // Late callbacks from session 1 must never affect session 2.
      await emitNative('onResult', {
        'sessionId': sid1,
        'recognizedWords': 'stale',
        'isFinal': true,
      });
      await emitNative('onError', {
        'sessionId': sid1,
        'errorMsg': 'error_client',
        'permanent': true,
      });
      await emitNative('onStatus', {'sessionId': sid1, 'status': 'done'});

      expect(results2, isEmpty);
      expect(errors2, isEmpty);
      expect(statuses2, isEmpty);

      await emitNative('onStatus', {'sessionId': sid2, 'status': 'listening'});
      expect(service.isListening, isTrue);
      await emitNative('onResult', {
        'sessionId': sid2,
        'recognizedWords': 'fresh',
        'isFinal': true,
      });
      expect(results2, ['fresh']);
      expect(service.isListening, isFalse);
    });

    test(
      'repeated cancelListening calls are safe and detach listening state',
      () async {
        final service = DeviceSpeechRecognitionService(
          useAndroidNativeBridge: true,
          androidClient: AndroidSpeechRecognizerClient(channel: channel),
        );

        await service.startListening(
          onResult: (_) {},
          onError: (_) {},
          onStatus: (_) {},
        );
        final sid =
            (calls.lastWhere((c) => c.method == 'startListening').arguments
                    as Map)['sessionId']
                as int;
        await emitNative('onStatus', {'sessionId': sid, 'status': 'listening'});
        expect(service.isListening, isTrue);

        await service.cancelListening();
        await service.cancelListening();
        await service.cancelListening();

        expect(service.isListening, isFalse);
        final cancelCalls = calls.where((c) => c.method == 'cancelListening');
        expect(cancelCalls.length, 3);
      },
    );

    test('re-attaches handlers cleanly if reused after dispose', () async {
      final service = DeviceSpeechRecognitionService(
        useAndroidNativeBridge: true,
        androidClient: AndroidSpeechRecognizerClient(channel: channel),
      );

      await service.startListening(
        onResult: (_) {},
        onError: (_) {},
        onStatus: (_) {},
      );
      await service.dispose();

      final results = <String>[];
      await service.startListening(
        onResult: (e) => results.add(e.recognizedWords),
        onError: (_) {},
        onStatus: (_) {},
      );
      final sid =
          (calls.lastWhere((c) => c.method == 'startListening').arguments
                  as Map)['sessionId']
              as int;
      await emitNative('onResult', {
        'sessionId': sid,
        'recognizedWords': 'restarted',
        'isFinal': true,
      });

      expect(results, ['restarted']);
    });

    test(
      'distinguishes permission denial from unavailable platform errors',
      () async {
        hasPermissionResponse = false;
        requestPermissionResponse = false;
        final deniedService = DeviceSpeechRecognitionService(
          useAndroidNativeBridge: true,
          androidClient: AndroidSpeechRecognizerClient(channel: channel),
        );

        await expectLater(
          deniedService.initialize(),
          throwsA(
            isA<SpeechRecognitionFailure>().having(
              (e) => e.kind,
              'kind',
              SpeechRecognitionErrorKind.permissionDenied,
            ),
          ),
        );

        // PlatformException during permission check must NOT report permissionDenied.
        hasPermissionError = PlatformException(code: 'plugin_error');
        final unavailableService = DeviceSpeechRecognitionService(
          useAndroidNativeBridge: true,
          androidClient: AndroidSpeechRecognizerClient(channel: channel),
        );

        await expectLater(
          unavailableService.initialize(),
          throwsA(
            isA<SpeechRecognitionFailure>().having(
              (e) => e.kind,
              'kind',
              SpeechRecognitionErrorKind.unavailable,
            ),
          ),
        );
      },
    );

    test(
      'maps startListening PlatformException cleanly and clears listening',
      () async {
        final service = DeviceSpeechRecognitionService(
          useAndroidNativeBridge: true,
          androidClient: AndroidSpeechRecognizerClient(channel: channel),
        );

        startError = PlatformException(code: 'unavailable');
        await expectLater(
          service.startListening(
            onResult: (_) {},
            onError: (_) {},
            onStatus: (_) {},
          ),
          throwsA(
            isA<SpeechRecognitionFailure>().having(
              (e) => e.kind,
              'kind',
              SpeechRecognitionErrorKind.unavailable,
            ),
          ),
        );
        expect(service.isListening, isFalse);

        startError = PlatformException(code: 'interrupted');
        await expectLater(
          service.startListening(
            onResult: (_) {},
            onError: (_) {},
            onStatus: (_) {},
          ),
          throwsA(
            isA<SpeechRecognitionFailure>().having(
              (e) => e.kind,
              'kind',
              SpeechRecognitionErrorKind.interrupted,
            ),
          ),
        );
        expect(service.isListening, isFalse);
      },
    );
  });

  group('SpeakingSessionScreen lifecycle cleanup', () {
    testWidgets(
      'pausing or hiding the app cancels active mic and stops TTS cleanly',
      (tester) async {
        const size = Size(412, 915);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final prefs = FakePreferencesService(hasCompletedOnboarding: true);
        final speech = FakeSpeechRecognitionService();
        final tts = FakeTtsService();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(prefs),
              speechRecognitionServiceProvider.overrideWithValue(speech),
              ttsServiceProvider.overrideWithValue(tts),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 31, 10)),
            ],
            child: const MediaQuery(
              data: MediaQueryData(size: size),
              child: LexivoraApp(),
            ),
          ),
        );
        await tester.pump(AppMotion.splashDelay);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Practice'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Open speaking practice'),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open speaking practice'));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Word pronunciation'),
          -150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Word pronunciation'));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.chevron_right_rounded).first);
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Speak'));
        await tester.tap(find.text('Speak'));
        // Do not call pumpAndSettle while the listening indicator pulses.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(speech.isListening, isTrue);

        final cancelsBefore = speech.cancelCalls;
        final stopsBefore = tts.stopCalls;

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(speech.cancelCalls, greaterThan(cancelsBefore));
        expect(tts.stopCalls, greaterThan(stopsBefore));
        expect(speech.isListening, isFalse);
      },
    );
  });
}
