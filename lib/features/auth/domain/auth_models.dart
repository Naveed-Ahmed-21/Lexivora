/// Authenticated Firebase Spark user profile.
class AuthUserProfile {
  const AuthUserProfile({
    required this.uid,
    required this.email,
    this.displayName,
    this.emailVerified = false,
  });

  final String uid;
  final String email;
  final String? displayName;
  final bool emailVerified;
}

/// Explicit authentication status for Lexivora's optional account layer.
enum AuthStatus {
  /// Resolving current authentication state.
  loading,

  /// Cloud auth is unavailable because real Firebase config is not present.
  unconfigured,

  /// Learner is using Lexivora in offline-capable guest mode (default).
  guest,

  /// Learner is signed into an optional Firebase Spark account.
  authenticated,
}

/// Immutable state snapshot exposed by `authControllerProvider`.
class AuthState {
  const AuthState({
    required this.status,
    this.user,
    this.isBusy = false,
    this.errorMessage,
    this.infoMessage,
  });

  const AuthState.guest({this.errorMessage, this.infoMessage})
    : status = AuthStatus.guest,
      user = null,
      isBusy = false;

  const AuthState.unconfigured({this.infoMessage})
    : status = AuthStatus.unconfigured,
      user = null,
      isBusy = false,
      errorMessage = null;

  const AuthState.loading()
    : status = AuthStatus.loading,
      user = null,
      isBusy = false,
      errorMessage = null,
      infoMessage = null;

  const AuthState.authenticated(
    AuthUserProfile this.user, {
    this.isBusy = false,
    this.errorMessage,
    this.infoMessage,
  }) : status = AuthStatus.authenticated;

  final AuthStatus status;
  final AuthUserProfile? user;
  final bool isBusy;
  final String? errorMessage;
  final String? infoMessage;

  bool get isSignedIn => status == AuthStatus.authenticated && user != null;
  bool get isGuest =>
      status == AuthStatus.guest || status == AuthStatus.unconfigured;

  AuthState copyWith({
    AuthStatus? status,
    AuthUserProfile? user,
    bool clearUser = false,
    bool? isBusy,
    String? errorMessage,
    bool clearError = false,
    String? infoMessage,
    bool clearInfo = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: clearUser ? null : (user ?? this.user),
      isBusy: isBusy ?? this.isBusy,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      infoMessage: clearInfo ? null : (infoMessage ?? this.infoMessage),
    );
  }
}
