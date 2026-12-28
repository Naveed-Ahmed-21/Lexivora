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
