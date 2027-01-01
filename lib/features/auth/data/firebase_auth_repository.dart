import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/errors/app_failure.dart';
import '../domain/auth_models.dart';
import '../domain/auth_repository.dart';

/// Firebase Spark implementation of [AuthRepository] supporting optional
/// email/password sign-in without forcing registration.
class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({FirebaseAuth? firebaseAuth})
    : _auth = firebaseAuth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;

  @override
  bool get isConfigured => true;

  @override
  AuthUserProfile? get currentUser => _toProfile(_auth.currentUser);

  @override
  Stream<AuthUserProfile?> authStateChanges() {
    return _auth.authStateChanges().map(_toProfile);
  }

  @override
  Future<AuthUserProfile> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = email.trim();
    _validateCredentials(email: normalizedEmail, password: password);

    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: normalizedEmail,
        password: password,
      );
      final user = credential.user;
      if (user == null) {
        throw const AuthFailure(
          'Sign-in did not return an account. Please try again.',
        );
      }
      return _toProfile(user)!;
    } on FirebaseAuthException catch (error) {
      throw mapFirebaseAuthException(error);
    } catch (_) {
      throw const NetworkFailure(
        'Could not sign in right now. Check your internet connection or '
        'continue as a guest.',
      );
    }
  }

  @override
  Future<AuthUserProfile> registerWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final normalizedEmail = email.trim();
    _validateCredentials(
      email: normalizedEmail,
      password: password,
      requireStrongPassword: true,
    );

    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: normalizedEmail,
        password: password,
      );
      final user = credential.user;
      if (user == null) {
        throw const AuthFailure(
          'Account creation did not complete. Please try again.',
        );
      }

      final trimmedName = displayName?.trim();
      if (trimmedName != null && trimmedName.isNotEmpty) {
        await user.updateDisplayName(trimmedName);
        await user.reload();
      }

      return _toProfile(_auth.currentUser ?? user)!;
    } on FirebaseAuthException catch (error) {
      throw mapFirebaseAuthException(error);
    } catch (_) {
      throw const NetworkFailure(
        'Could not create your account right now. Check your internet '
        'connection or continue as a guest.',
      );
    }
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    final normalizedEmail = email.trim();
    if (!_looksLikeEmail(normalizedEmail)) {
      throw const AuthFailure('Enter a valid email address first.');
    }

    try {
      await _auth.sendPasswordResetEmail(email: normalizedEmail);
    } on FirebaseAuthException catch (error) {
      // Never disclose whether an email address belongs to an existing account.
      if (error.code == 'user-not-found') {
        return;
      }
      throw mapFirebaseAuthException(error);
    } catch (_) {
      throw const NetworkFailure(
        'Could not request a reset email right now. Please try again later.',
      );
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } on FirebaseAuthException catch (error) {
      throw mapFirebaseAuthException(error);
    }
  }

  @override
  Future<AuthUserProfile?> updateDisplayName(String displayName) async {
    final user = _auth.currentUser;
    if (user == null) return null;
    try {
      final trimmed = displayName.trim();
      await user.updateDisplayName(trimmed.isEmpty ? null : trimmed);
      await user.reload();
      return _toProfile(_auth.currentUser ?? user);
    } on FirebaseAuthException catch (error) {
      throw mapFirebaseAuthException(error);
    } catch (_) {
      throw const NetworkFailure(
        'Saved on this device, but could not update your account profile online '
        'right now.',
      );
    }
  }

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async {
    final user = _auth.currentUser;
    if (user == null) return null;
    try {
      return await user.getIdToken(forceRefresh);
    } catch (_) {
      return null;
    }
  }

  static AuthUserProfile? _toProfile(User? user) {
    if (user == null) return null;
    return AuthUserProfile(
      uid: user.uid,
      email: user.email ?? '',
      displayName: user.displayName,
      emailVerified: user.emailVerified,
    );
  }

  static void _validateCredentials({
    required String email,
    required String password,
    bool requireStrongPassword = false,
  }) {
    if (!_looksLikeEmail(email)) {
      throw const AuthFailure('Enter a valid email address.');
    }
    if (password.isEmpty) {
      throw const AuthFailure('Enter your password.');
    }
    if (requireStrongPassword && password.length < 6) {
      throw const AuthFailure('Password must be at least 6 characters.');
    }
  }

  static bool _looksLikeEmail(String email) {
    final atIndex = email.indexOf('@');
    final dotIndex = email.lastIndexOf('.');
    return atIndex > 0 && dotIndex > atIndex + 1 && dotIndex < email.length - 1;
  }

  /// Maps raw [FirebaseAuthException] codes to clear, user-safe messages.
  static AuthFailure mapFirebaseAuthException(FirebaseAuthException error) {
    return switch (error.code) {
      'invalid-email' => const AuthFailure(
        'That email address does not look valid.',
        code: 'invalid-email',
      ),
      'user-not-found' ||
      'wrong-password' ||
      'invalid-credential' => const AuthFailure(
        'Incorrect email or password.',
        code: 'invalid-credential',
      ),
      'email-already-in-use' => const AuthFailure(
        'An account already exists with this email address.',
        code: 'email-already-in-use',
      ),
      'weak-password' => const AuthFailure(
        'Choose a stronger password (at least 6 characters).',
        code: 'weak-password',
      ),
      'network-request-failed' => const AuthFailure(
        'No internet connection. You can keep learning offline as a guest.',
        code: 'network-request-failed',
      ),
      'too-many-requests' => const AuthFailure(
        'Too many attempts. Please wait a moment and try again.',
        code: 'too-many-requests',
      ),
      'user-disabled' => const AuthFailure(
        'This account has been disabled.',
        code: 'user-disabled',
      ),
      'operation-not-allowed' => const AuthFailure(
        'Email/password sign-in is not enabled right now.',
        code: 'operation-not-allowed',
      ),
      _ => AuthFailure(
        'Authentication failed. Please try again.',
        code: error.code,
      ),
    };
  }
}
