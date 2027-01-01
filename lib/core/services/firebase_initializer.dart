import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Current availability state of optional Firebase Spark services.
enum FirebaseInitState {
  /// Firebase initialized successfully using real platform configuration.
  configured,

  /// Real Firebase configuration files are missing (`google-services.json`,
  /// `GoogleService-Info.plist`, or `firebase_options.dart`). App runs in
  /// local-first guest mode.
  missingConfig,

  /// Firebase initialization threw an unexpected runtime error. App falls
  /// back cleanly to local-first guest mode.
  failed,
}

/// Immutable result describing Firebase initialization at startup.
class FirebaseInitStatus {
  const FirebaseInitStatus({required this.state, this.message});

  static const FirebaseInitStatus missingConfig = FirebaseInitStatus(
    state: FirebaseInitState.missingConfig,
    message:
        'Cloud sync is not configured yet. You can continue learning offline '
        'in guest mode.',
  );

  final FirebaseInitState state;
  final String? message;

  bool get isConfigured => state == FirebaseInitState.configured;
}

/// Safely initializes Firebase Spark without inventing fake credentials or
/// blocking offline guest usage.
class FirebaseInitializer {
  const FirebaseInitializer._();

  /// Attempts to initialize the default Firebase app from native platform
  /// configuration (`google-services.json` on Android,
  /// `GoogleService-Info.plist` on iOS).
  ///
  /// When real configuration is absent, returns
  /// [FirebaseInitStatus.missingConfig] so the app stays fully functional in
  /// local-first guest mode.
  static Future<FirebaseInitStatus> initialize({
    FirebaseOptions? options,
    Future<void> Function(FirebaseOptions? options)? initializer,
  }) async {
    try {
      final initFn = initializer ?? _defaultInitialize;
      await initFn(options);
      return const FirebaseInitStatus(state: FirebaseInitState.configured);
    } on FirebaseException catch (error) {
      final lowered = '${error.code} ${error.message ?? ''}'.toLowerCase();
      if (_looksLikeMissingConfig(lowered)) {
        return FirebaseInitStatus.missingConfig;
      }
      if (kDebugMode) {
        debugPrint('[LexivoraFirebase] Initialization failed: ${error.code}');
      }
      return const FirebaseInitStatus(
        state: FirebaseInitState.failed,
        message:
            'Cloud services could not start right now. You can continue '
            'learning offline in guest mode.',
      );
    } catch (error) {
      final lowered = error.toString().toLowerCase();
      if (_looksLikeMissingConfig(lowered)) {
        return FirebaseInitStatus.missingConfig;
      }
      if (kDebugMode) {
        debugPrint(
          '[LexivoraFirebase] Unexpected initialization error: $error',
        );
      }
      return const FirebaseInitStatus(
        state: FirebaseInitState.failed,
        message:
            'Cloud services could not start right now. You can continue '
            'learning offline in guest mode.',
      );
    }
  }

  static Future<void> _defaultInitialize(FirebaseOptions? options) async {
    if (Firebase.apps.isNotEmpty) return;
    if (options != null) {
      await Firebase.initializeApp(options: options);
    } else {
      await Firebase.initializeApp();
    }
  }

  static bool _looksLikeMissingConfig(String text) {
    return text.contains('no-app') ||
        text.contains('missing') ||
        text.contains('default firebaseapp') ||
        text.contains('google-services') ||
        text.contains('googleservice-info') ||
        text.contains('api key') ||
        text.contains('not initialized') ||
        text.contains('failed to load firebaseoptions') ||
        text.contains('configuration') ||
        text.contains('no firebase app');
  }
}
