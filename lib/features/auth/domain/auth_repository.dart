import 'auth_models.dart';

/// Repository abstraction for optional Firebase Spark email/password auth.
///
/// Guest mode must continue working even when no user is signed in or when
/// Firebase is not configured.
abstract interface class AuthRepository {
  /// Whether this repository is backed by a configured Firebase Auth instance.
  bool get isConfigured;

  /// Currently signed-in user, or `null` in guest mode.
  AuthUserProfile? get currentUser;

  /// Stream emitting `null` for guest mode or the authenticated profile.
  Stream<AuthUserProfile?> authStateChanges();

  Future<AuthUserProfile> signInWithEmail({
    required String email,
    required String password,
  });

  Future<AuthUserProfile> registerWithEmail({
    required String email,
    required String password,
    String? displayName,
  });

  Future<void> sendPasswordResetEmail(String email);

  Future<void> signOut();

  /// Updates the signed-in user's Firebase Auth display name, if supported.
  Future<AuthUserProfile?> updateDisplayName(String displayName);

  /// Returns a fresh Firebase ID token for authenticating backend requests, or
  /// `null` when signed out / unconfigured.
  Future<String?> getIdToken({bool forceRefresh = false});
}
