import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../shared/providers/app_providers.dart';
import '../../settings/domain/app_info.dart';
import '../data/firebase_auth_repository.dart';
import '../data/guest_only_auth_repository.dart';
import '../domain/auth_models.dart';
import '../domain/auth_repository.dart';

/// Persisted acceptance record for Terms and Conditions scoped per user UID.
class TermsAcceptanceRecord {
  const TermsAcceptanceRecord({
    required this.uid,
    required this.version,
    required this.acceptedAt,
  });

  final String uid;
  final String version;
  final DateTime acceptedAt;

  Map<String, Object?> toMap() => {
    'version': version,
    'acceptedAt': acceptedAt.toUtc().toIso8601String(),
  };

  static TermsAcceptanceRecord? tryFromMap(String uid, Object? raw) {
    if (raw is! Map) return null;
    final rawVersion = raw['version'];
    final rawAcceptedAt = raw['acceptedAt'];
    if (rawVersion is! String || rawVersion.trim().isEmpty) return null;
    if (rawAcceptedAt is! String) return null;
    final parsed = DateTime.tryParse(rawAcceptedAt);
    if (parsed == null) return null;
    return TermsAcceptanceRecord(
      uid: uid,
      version: rawVersion.trim(),
      acceptedAt: parsed.toUtc(),
    );
  }
}

/// Provides [AuthRepository], safely falling back to
/// [GuestOnlyAuthRepository] when real Firebase configuration files are absent.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final firebaseStatus = ref.watch(firebaseStatusProvider);
  if (!firebaseStatus.isConfigured) {
    return const GuestOnlyAuthRepository();
  }
  return FirebaseAuthRepository();
});

/// Riverpod 3 controller managing optional cloud authentication state.
///
/// Guest mode works seamlessly when signed out or unconfigured.
class AuthController extends Notifier<AuthState> {
  StreamSubscription<AuthUserProfile?>? _authSubscription;
  int _authOpGeneration = 0;
  bool _signingOut = false;

  @override
  AuthState build() {
    final repository = ref.watch(authRepositoryProvider);
    final firebaseStatus = ref.watch(firebaseStatusProvider);

    _authSubscription?.cancel();
    _authSubscription = null;
    _authOpGeneration++;
    _signingOut = false;

    if (!repository.isConfigured) {
      return AuthState.unconfigured(
        infoMessage:
            firebaseStatus.message ??
            GuestOnlyAuthRepository.setupRequiredMessage,
      );
    }

    _authSubscription = repository.authStateChanges().listen(
      (user) {
        if (!ref.mounted) return;
        if (user == null) {
          if (_signingOut || (state.isBusy && !state.isSignedIn)) return;
          state = const AuthState.guest();
        } else {
          if (_signingOut) return;
          final sameUser = state.isSignedIn && state.user?.uid == user.uid;
          final unchanged =
              sameUser &&
              !state.isBusy &&
              state.user?.email == user.email &&
              state.user?.displayName == user.displayName &&
              state.user?.emailVerified == user.emailVerified;
          if (unchanged) return;
          state = AuthState.authenticated(
            user,
            infoMessage: sameUser ? state.infoMessage : null,
          );
        }
      },
      onError: (_) {
        if (!ref.mounted) return;
        // Never downgrade an already signed-in session to guest on a transient
        // auth stream error (e.g. brief network interruption).
        if (state.isSignedIn) {
          state = state.copyWith(
            isBusy: false,
            errorMessage:
                'Could not verify account status right now. Continuing with '
                'your current session.',
          );
          return;
        }
        state = state.copyWith(
          status: AuthStatus.guest,
          clearUser: true,
          isBusy: false,
          errorMessage:
              'Could not verify account status. Continuing in offline guest '
              'mode.',
        );
      },
    );

    ref.onDispose(() {
      _authOpGeneration++;
      _authSubscription?.cancel();
      _authSubscription = null;
    });

    final current = repository.currentUser;
    if (current != null) {
      return AuthState.authenticated(current);
    }
    return const AuthState.guest();
  }

  /// Reads the stored Terms acceptance record for [uid], or `null` if missing.
  TermsAcceptanceRecord? getTermsAcceptanceForUid(String uid) {
    final raw = ref.read(preferencesServiceProvider).getTermsAcceptanceJson();
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return TermsAcceptanceRecord.tryFromMap(uid, decoded[uid]);
    } on FormatException {
      return null;
    }
  }

  Future<void> _saveTermsAcceptance({
    required String uid,
    required String version,
  }) async {
    final prefs = ref.read(preferencesServiceProvider);
    final clock = ref.read(clockProvider);
    final map = <String, Object?>{};
    final raw = prefs.getTermsAcceptanceJson();
    if (raw != null && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            if (entry.key is String) {
              map[entry.key as String] = entry.value;
            }
          }
        }
      } on FormatException {
        // Preserve cleanly by replacing corrupt JSON only for this write.
      }
    }
    final record = TermsAcceptanceRecord(
      uid: uid,
      version: version,
      acceptedAt: clock().toUtc(),
    );
    map[uid] = record.toMap();
    await prefs.saveTermsAcceptanceJson(jsonEncode(map));
  }

  Future<bool> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final repository = ref.read(authRepositoryProvider);
    if (!repository.isConfigured) {
      state = state.copyWith(
        errorMessage: GuestOnlyAuthRepository.setupRequiredMessage,
        clearInfo: true,
      );
      return false;
    }

    final gen = ++_authOpGeneration;
    _signingOut = false;
    state = state.copyWith(isBusy: true, clearError: true, clearInfo: true);
    try {
      final profile = await repository.signInWithEmail(
        email: email.trim(),
        password: password,
      );
      if (!ref.mounted || gen != _authOpGeneration) return false;
      state = AuthState.authenticated(
        profile,
        infoMessage: 'Signed in. You can now sync your guest progress.',
      );
      return true;
    } on AppFailure catch (failure) {
      if (!ref.mounted || gen != _authOpGeneration) return false;
      state = state.copyWith(isBusy: false, errorMessage: failure.message);
      return false;
    } catch (_) {
      if (!ref.mounted || gen != _authOpGeneration) return false;
      state = state.copyWith(
        isBusy: false,
        errorMessage:
            'Unable to sign in right now. You can continue learning offline.',
      );
      return false;
    }
  }

  Future<bool> registerWithEmail({
    required String email,
    required String password,
    String? displayName,
    bool acceptedTerms = false,
    String termsVersion = AppInfo.termsVersion,
  }) async {
    final repository = ref.read(authRepositoryProvider);
    if (!repository.isConfigured) {
      state = state.copyWith(
        errorMessage: GuestOnlyAuthRepository.setupRequiredMessage,
        clearInfo: true,
      );
      return false;
    }
    if (!acceptedTerms) {
      state = state.copyWith(
        isBusy: false,
        errorMessage:
            'Please agree to the Terms and Conditions and Privacy Policy to '
            'create an account.',
        clearInfo: true,
      );
      return false;
    }

    final gen = ++_authOpGeneration;
    _signingOut = false;
    state = state.copyWith(isBusy: true, clearError: true, clearInfo: true);
    try {
      final trimmedName = displayName?.trim();
      final profile = await repository.registerWithEmail(
        email: email.trim(),
        password: password,
        displayName: trimmedName,
      );
      await _saveTermsAcceptance(uid: profile.uid, version: termsVersion);
      if (!ref.mounted || gen != _authOpGeneration) return false;
      state = AuthState.authenticated(
        profile,
        infoMessage: 'Account created. Local guest progress is preserved on this device.',
      );
      return true;
    } on AppFailure catch (failure) {
      if (!ref.mounted || gen != _authOpGeneration) return false;
      state = state.copyWith(isBusy: false, errorMessage: failure.message);
      return false;
    } catch (_) {
      if (!ref.mounted || gen != _authOpGeneration) return false;
      state = state.copyWith(
        isBusy: false,
        errorMessage:
            'Unable to create an account right now. Your guest progress is '
            'safe.',
      );
      return false;
    }
  }

  Future<bool> sendPasswordReset(String email) async {
    final repository = ref.read(authRepositoryProvider);
    if (!repository.isConfigured) {
      state = state.copyWith(
        errorMessage: GuestOnlyAuthRepository.setupRequiredMessage,
        clearInfo: true,
      );
      return false;
    }

    final trimmedEmail = email.trim();
    final gen = ++_authOpGeneration;
    state = state.copyWith(isBusy: true, clearError: true, clearInfo: true);
    try {
      await repository.sendPasswordResetEmail(trimmedEmail);
      if (!ref.mounted || gen != _authOpGeneration) return false;
      state = state.copyWith(
        isBusy: false,
        infoMessage:
            'If an account matches that email address, a password reset link '
            'has been requested. Please check your inbox and spam/junk folder.',
      );
      return true;
    } on AppFailure catch (failure) {
      if (!ref.mounted || gen != _authOpGeneration) return false;
      state = state.copyWith(isBusy: false, errorMessage: failure.message);
      return false;
    } catch (_) {
      if (!ref.mounted || gen != _authOpGeneration) return false;
      state = state.copyWith(
        isBusy: false,
        errorMessage:
            'Could not request a password reset right now. Please try again '
            'later.',
      );
      return false;
    }
  }

  Future<bool> signOut() async {
    final repository = ref.read(authRepositoryProvider);
    final gen = ++_authOpGeneration;
    _signingOut = true;
    state = state.copyWith(isBusy: true, clearError: true, clearInfo: true);
    try {
      await repository.signOut();
      if (!ref.mounted || gen != _authOpGeneration) return false;
      _signingOut = false;
      state = repository.isConfigured
          ? const AuthState.guest(
              infoMessage:
                  'Signed out. Your local learning progress remains on this '
                  'device.',
            )
          : const AuthState.unconfigured(
              infoMessage: GuestOnlyAuthRepository.setupRequiredMessage,
            );
      return true;
    } on AppFailure catch (failure) {
      if (!ref.mounted || gen != _authOpGeneration) return false;
      _signingOut = false;
      state = state.copyWith(isBusy: false, errorMessage: failure.message);
      return false;
    } catch (_) {
      if (!ref.mounted || gen != _authOpGeneration) return false;
      _signingOut = false;
      state = state.copyWith(
        isBusy: false,
        errorMessage: 'Could not sign out right now. Please try again.',
      );
      return false;
    }
  }

  Future<String?> updateDisplayName(String displayName) async {
    final repository = ref.read(authRepositoryProvider);
    if (!repository.isConfigured || !state.isSignedIn) return null;
    final expectedUid = state.user?.uid;
    final gen = _authOpGeneration;
    try {
      final updated = await repository.updateDisplayName(displayName);
      if (updated != null &&
          ref.mounted &&
          gen == _authOpGeneration &&
          state.user?.uid == expectedUid) {
        state = AuthState.authenticated(updated);
      }
      return null;
    } on AppFailure catch (failure) {
      return failure.message;
    }
  }

  void clearMessages() {
    state = state.copyWith(clearError: true, clearInfo: true);
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

final currentAuthUserProvider = Provider<AuthUserProfile?>(
  (ref) => ref.watch(authControllerProvider).user,
);

final isSignedInProvider = Provider<bool>(
  (ref) => ref.watch(authControllerProvider).isSignedIn,
);
