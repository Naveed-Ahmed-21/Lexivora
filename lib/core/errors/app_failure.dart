/// Typed, user-safe failure returned by services and repositories.
sealed class AppFailure implements Exception {
  const AppFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Failure raised when local storage cannot be read or updated.
final class StorageFailure extends AppFailure {
  const StorageFailure(super.message);
}

/// Failure raised when text-to-speech playback is unavailable or fails.
final class SpeechPlaybackFailure extends AppFailure {
  const SpeechPlaybackFailure(super.message);
}

/// Failure raised when a requested record does not exist.
final class NotFoundFailure extends AppFailure {
  const NotFoundFailure(super.message);
}

/// Failure raised during optional Firebase authentication operations.
final class AuthFailure extends AppFailure {
  const AuthFailure(super.message, {this.code});

  /// Optional provider error code (e.g. `invalid-credential`).
  final String? code;
}

/// Failure raised when a network or cloud sync request fails.
final class NetworkFailure extends AppFailure {
  const NetworkFailure(super.message);
}

/// Failure raised when AI backend endpoints are disabled or unconfigured.
final class AiUnavailableFailure extends AppFailure {
  const AiUnavailableFailure(super.message, {this.code = 'ai_disabled'});

  final String code;
}

/// Failure raised when an external AI provider enforces a rate limit (HTTP 429).
final class RateLimitFailure extends AppFailure {
  const RateLimitFailure(super.message, {this.retryAfterSeconds});

  final int? retryAfterSeconds;
}

/// Specific reason a speech-recognition operation could not complete.
enum SpeechRecognitionErrorKind {
  permissionDenied,
  unavailable,
  timeout,
  noSpeech,
  interrupted,
  network,
  unexpected,
}

/// Failure raised when device speech recognition is unavailable or errors.
final class SpeechRecognitionFailure extends AppFailure {
  const SpeechRecognitionFailure(
    super.message, {
    this.kind = SpeechRecognitionErrorKind.unexpected,
  });

  final SpeechRecognitionErrorKind kind;
}
