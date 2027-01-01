import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/identity/app_identity.dart';
import '../../core/identity/identity_providers.dart';
import '../../core/services/firebase_initializer.dart';
import '../../core/services/preferences_service.dart';
import '../../core/services/speech_recognition_service.dart';
import '../../core/services/tts_service.dart';

/// Availability status for optional cloud services.
///
/// Defaults to [FirebaseInitStatus.missingConfig] so tests and local-only runs
/// operate safely in guest mode without external configuration.
final firebaseStatusProvider = Provider<FirebaseInitStatus>(
  (ref) => FirebaseInitStatus.missingConfig,
);

/// Provides identity-scoped local preferences storage.
///
/// In production (`main.dart` overrides [rawSharedPreferencesProvider]), this
/// provider reacts automatically to [activeIdentityProvider], guaranteeing
/// strict storage isolation between guest, User A, User B, and logged-out
/// empty scope (`scope__none__`).
///
/// Standalone unit/widget tests may continue overriding this provider directly.
final preferencesServiceProvider = Provider<PreferencesService>((ref) {
  final rawPrefs = ref.watch(rawSharedPreferencesProvider);
  if (rawPrefs == null) {
    throw UnimplementedError(
      'rawSharedPreferencesProvider (or preferencesServiceProvider) must be '
      'overridden in ProviderScope.',
    );
  }
  final identity = ref.watch(activeIdentityProvider);
  final namespace = identity?.namespacePrefix ?? AppIdentity.emptyScopePrefix;
  return SharedPreferencesService(rawPrefs, namespace: namespace);
});

/// Provides device text-to-speech playback behind a testable abstraction.
final ttsServiceProvider = Provider<TtsService>((ref) {
  final prefs = ref.read(preferencesServiceProvider);
  final service = FlutterTtsService(
    initialPreferredLocale: prefs.preferredAccentLocale,
    initialPreferredVoiceName: prefs.preferredTtsVoiceName,
    initialPreferredVoiceLocale: prefs.preferredTtsVoiceLocale,
  );
  ref.onDispose(service.dispose);
  return service;
});

/// Provides device speech-to-text recognition behind a testable abstraction.
final speechRecognitionServiceProvider = Provider<SpeechRecognitionService>((
  ref,
) {
  final service = DeviceSpeechRecognitionService();
  ref.onDispose(service.dispose);
  return service;
});

/// Clock provider returning the current local [DateTime].
///
/// Overridable in tests to verify date-boundary behavior deterministically.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
