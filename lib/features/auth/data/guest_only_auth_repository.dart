import '../../../core/errors/app_failure.dart';
import '../domain/auth_models.dart';
import '../domain/auth_repository.dart';

/// Safe fallback [AuthRepository] used when real Firebase configuration files
/// are not yet present in the project.
///
/// Guarantees guest mode keeps working offline without inventing fake accounts.
class GuestOnlyAuthRepository implements AuthRepository {
  const GuestOnlyAuthRepository();

  static const String setupRequiredMessage =
      'Cloud sync is not configured in this build yet. Add your cloud '
      'configuration files to enable optional sign-in.';

  @override
  bool get isConfigured => false;

  @override
  AuthUserProfile? get currentUser => null;

  @override
  Stream<AuthUserProfile?> authStateChanges() =>
      Stream<AuthUserProfile?>.value(null);

  @override
  Future<AuthUserProfile> signInWithEmail({
    required String email,
    required String password,
  }) async {
    throw const AuthFailure(
      setupRequiredMessage,
      code: 'firebase-unconfigured',
    );
  }

  @override
  Future<AuthUserProfile> registerWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    throw const AuthFailure(
      setupRequiredMessage,
      code: 'firebase-unconfigured',
    );
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    throw const AuthFailure(
      setupRequiredMessage,
      code: 'firebase-unconfigured',
    );
  }

  @override
  Future<void> signOut() async {}

  @override
  Future<AuthUserProfile?> updateDisplayName(String displayName) async => null;

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async => null;
}
