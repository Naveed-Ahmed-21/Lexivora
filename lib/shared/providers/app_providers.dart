import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/preferences_service.dart';
import '../../core/services/tts_service.dart';

/// Provides local preferences storage.
///
/// Must be overridden in `main.dart` (with `SharedPreferencesService`) or in
/// tests (with an in-memory fake).
final preferencesServiceProvider = Provider<PreferencesService>((ref) {
  throw UnimplementedError(
    'preferencesServiceProvider must be overridden in ProviderScope.',
  );
});

/// Provides device text-to-speech playback behind a testable abstraction.
final ttsServiceProvider = Provider<TtsService>((ref) {
  final service = FlutterTtsService();
  ref.onDispose(service.dispose);
  return service;
});

/// Clock provider returning the current local [DateTime].
///
/// Overridable in tests to verify date-boundary behavior deterministically.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
