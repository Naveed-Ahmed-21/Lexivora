import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/core/services/firebase_initializer.dart';
import 'package:lexivora/features/auth/application/auth_providers.dart';
import 'package:lexivora/features/auth/data/guest_only_auth_repository.dart';
import 'package:lexivora/features/auth/domain/auth_models.dart';
import 'package:lexivora/features/auth/domain/auth_repository.dart';
import 'package:lexivora/features/auth/presentation/account_screen.dart';
import 'package:lexivora/features/settings/domain/app_info.dart';
import 'package:lexivora/features/sync/application/sync_providers.dart';
import 'package:lexivora/features/sync/data/firestore_sync_repository.dart';
import 'package:lexivora/features/sync/domain/sync_models.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository();

  final bool configured = true;
  final _controller = StreamController<AuthUserProfile?>.broadcast();
  AuthUserProfile? _user;
  AppFailure? nextFailure;
  int signOutCalls = 0;
  int resetCalls = 0;
  String? lastPassword;
  String? lastEmail;
  String? lastDisplayName;
  String? lastResetEmail;
  String nextUid = 'uid_1';
  Completer<AuthUserProfile>? pendingSignIn;

  @override
  bool get isConfigured => configured;

  @override
  AuthUserProfile? get currentUser => _user;

  @override
  Stream<AuthUserProfile?> authStateChanges() => _controller.stream;

  @override
  Future<AuthUserProfile> signInWithEmail({
    required String email,
    required String password,
  }) async {
    lastEmail = email;
    lastPassword = password;
    if (pendingSignIn != null) {
      return pendingSignIn!.future;
    }
    if (nextFailure != null) throw nextFailure!;
    _user = AuthUserProfile(uid: nextUid, email: email);
    _controller.add(_user);
    return _user!;
  }

  @override
  Future<AuthUserProfile> registerWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    lastEmail = email;
    lastPassword = password;
    lastDisplayName = displayName;
    if (nextFailure != null) throw nextFailure!;
    _user = AuthUserProfile(
      uid: 'uid_2',
      email: email,
      displayName: displayName,
    );
    _controller.add(_user);
    return _user!;
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    resetCalls++;
    lastResetEmail = email;
    if (nextFailure != null) throw nextFailure!;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    _user = null;
    _controller.add(null);
  }

  @override
  Future<AuthUserProfile?> updateDisplayName(String displayName) async {
    if (_user == null) return null;
    _user = AuthUserProfile(
      uid: _user!.uid,
      email: _user!.email,
      displayName: displayName,
      emailVerified: _user!.emailVerified,
    );
    _controller.add(_user);
    return _user;
  }

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async =>
      _user == null ? null : 'fake-token';

  Future<void> dispose() => _controller.close();
}

void main() {
  group('FirebaseInitializer', () {
    test('reports configured when initializer completes', () async {
      final status = await FirebaseInitializer.initialize(
        initializer: (_) async {},
      );
      expect(status.state, FirebaseInitState.configured);
      expect(status.isConfigured, isTrue);
    });

    test('reports missingConfig when default app config is absent', () async {
      final status = await FirebaseInitializer.initialize(
        initializer: (_) async {
          throw Exception('No Firebase App created — google-services missing');
        },
      );
      expect(status.state, FirebaseInitState.missingConfig);
      expect(status.isConfigured, isFalse);
    });

    test('reports failed cleanly on unexpected runtime error', () async {
      final status = await FirebaseInitializer.initialize(
        initializer: (_) async {
          throw StateError('boom');
        },
      );
      expect(status.state, FirebaseInitState.failed);
      expect(status.isConfigured, isFalse);
      expect(status.message, contains('guest mode'));
    });
  });

  group('GuestOnlyAuthRepository', () {
    test('keeps guest mode active and rejects auth actions honestly', () async {
      const repo = GuestOnlyAuthRepository();
      expect(repo.isConfigured, isFalse);
      expect(repo.currentUser, isNull);
      expect(await repo.getIdToken(), isNull);
      expect(await repo.authStateChanges().first, isNull);

      await expectLater(
        repo.signInWithEmail(email: 'a@b.com', password: 'secret'),
        throwsA(isA<AuthFailure>()),
      );
      await expectLater(
        repo.registerWithEmail(email: 'a@b.com', password: 'secret'),
        throwsA(isA<AuthFailure>()),
      );
      await expectLater(
        repo.sendPasswordResetEmail('a@b.com'),
        throwsA(isA<AuthFailure>()),
      );
    });
  });

  group('AuthController', () {
    test('defaults to unconfigured guest state when Firebase missing', () {
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(
            FakePreferencesService(),
          ),
          firebaseStatusProvider.overrideWithValue(
            FirebaseInitStatus.missingConfig,
          ),
        ],
      );
      addTearDown(container.dispose);

      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.unconfigured);
      expect(state.isGuest, isTrue);
      expect(state.isSignedIn, isFalse);
    });

    test(
      'supports sign-in, error handling, registration, and sign-out',
      () async {
        final fakeRepo = _FakeAuthRepository();
        addTearDown(fakeRepo.dispose);

        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(
              FakePreferencesService(),
            ),
            firebaseStatusProvider.overrideWithValue(
              const FirebaseInitStatus(state: FirebaseInitState.configured),
            ),
            authRepositoryProvider.overrideWithValue(fakeRepo),
          ],
        );
        addTearDown(container.dispose);

        expect(container.read(authControllerProvider).status, AuthStatus.guest);

        fakeRepo.nextFailure = const AuthFailure(
          'Incorrect email or password.',
        );
        final failed = await container
            .read(authControllerProvider.notifier)
            .signInWithEmail(email: 'user@example.com', password: 'bad');
        expect(failed, isFalse);
        expect(
          container.read(authControllerProvider).errorMessage,
          'Incorrect email or password.',
        );

        fakeRepo.nextFailure = null;
        final signedIn = await container
            .read(authControllerProvider.notifier)
            .signInWithEmail(email: 'user@example.com', password: 'good');
        expect(signedIn, isTrue);
        expect(container.read(isSignedInProvider), isTrue);
        expect(
          container.read(currentAuthUserProvider)?.email,
          'user@example.com',
        );

        await container.read(authControllerProvider.notifier).signOut();
        expect(fakeRepo.signOutCalls, 1);
        expect(container.read(authControllerProvider).status, AuthStatus.guest);
      },
    );
  });

  group('AccountScreen widget', () {
    testWidgets('shows guest mode, setup notice, and AI unavailable state', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesServiceProvider.overrideWithValue(
              FakePreferencesService(),
            ),
            firebaseStatusProvider.overrideWithValue(
              FirebaseInitStatus.missingConfig,
            ),
          ],
          child: const MaterialApp(home: AccountScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Guest mode (offline-first)'), findsOneWidget);
      expect(find.text('Cloud account setup'), findsOneWidget);
      expect(find.text('AI feedback unavailable'), findsOneWidget);
      expect(find.textContaining('Offline speaking practice'), findsWidgets);
    });

    testWidgets(
      'registration validates password match, toggles visibility independently, '
      'requires terms checkbox, and trims name/email without modifying password',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final fakeRepo = _FakeAuthRepository();
        final prefs = FakePreferencesService();
        addTearDown(fakeRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(prefs),
              firebaseStatusProvider.overrideWithValue(
                const FirebaseInitStatus(state: FirebaseInitState.configured),
              ),
              authRepositoryProvider.overrideWithValue(fakeRepo),
              cloudSyncRepositoryProvider.overrideWithValue(
                const UnconfiguredCloudSyncRepository(),
              ),
              clockProvider.overrideWithValue(
                () => DateTime.utc(2027, 1, 1, 12, 0),
              ),
            ],
            child: const MaterialApp(home: AccountScreen()),
          ),
        );
        await tester.pumpAndSettle();

        // Switch to Create account mode.
        await tester.tap(find.text('New here? Create account'));
        await tester.pumpAndSettle();

        final fields = find.byType(TextFormField);
        expect(fields, findsNWidgets(4));

        // Password and Confirm Password start obscured and toggle independently.
        await tester.ensureVisible(find.byTooltip('Show password'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Show password'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Hide password'), findsOneWidget);
        expect(find.byTooltip('Show confirm password'), findsOneWidget);

        await tester.ensureVisible(find.byTooltip('Show confirm password'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Show confirm password'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Hide confirm password'), findsOneWidget);

        // Create account button disabled while terms unchecked.
        await tester.ensureVisible(
          find.widgetWithText(ElevatedButton, 'Create account'),
        );
        await tester.pumpAndSettle();
        final createButton = tester.widget<ElevatedButton>(
          find.widgetWithText(ElevatedButton, 'Create account'),
        );
        expect(createButton.onPressed, isNull);

        await tester.enterText(fields.at(0), '  Asha Rao  ');
        await tester.enterText(fields.at(1), '  asha@example.com  ');
        await tester.enterText(fields.at(2), '  Secret12  ');
        await tester.enterText(fields.at(3), 'Mismatch12');

        await tester.ensureVisible(find.byType(Checkbox));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(Checkbox));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Create account'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Create account'));
        await tester.pumpAndSettle();
        expect(find.text('Passwords do not match.'), findsOneWidget);
        expect(fakeRepo.lastEmail, isNull);

        // Fix confirm password and submit.
        await tester.enterText(fields.at(3), '  Secret12  ');
        await tester.ensureVisible(find.text('Create account'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Create account'));
        await tester.pumpAndSettle();

        expect(fakeRepo.lastDisplayName, 'Asha Rao');
        expect(fakeRepo.lastEmail, 'asha@example.com');
        // Password must NOT be trimmed.
        expect(fakeRepo.lastPassword, '  Secret12  ');
        expect(find.text('Signed in'), findsOneWidget);
        expect(find.text('asha@example.com'), findsOneWidget);
        expect(prefs.getTermsAcceptanceJson(), contains(AppInfo.termsVersion));
      },
    );

    testWidgets(
      'logout clears old name, email, register mode, and preserves local data',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final fakeRepo = _FakeAuthRepository();
        final prefs = FakePreferencesService();
        await prefs.saveDailyWordIds('2027-01-01', ['word_001']);
        addTearDown(fakeRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(prefs),
              firebaseStatusProvider.overrideWithValue(
                const FirebaseInitStatus(state: FirebaseInitState.configured),
              ),
              authRepositoryProvider.overrideWithValue(fakeRepo),
              cloudSyncRepositoryProvider.overrideWithValue(
                const UnconfiguredCloudSyncRepository(),
              ),
            ],
            child: const MaterialApp(home: AccountScreen()),
          ),
        );
        await tester.pumpAndSettle();

        // Register first user.
        await tester.tap(find.text('New here? Create account'));
        await tester.pumpAndSettle();
        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(0), 'Old Name');
        await tester.enterText(fields.at(1), 'old@example.com');
        await tester.enterText(fields.at(2), 'Password1');
        await tester.enterText(fields.at(3), 'Password1');
        await tester.ensureVisible(find.byType(Checkbox));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(Checkbox));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Create account'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Create account'));
        await tester.pumpAndSettle();
        expect(find.text('Signed in'), findsOneWidget);

        // Sign out — should return to clean Sign in mode with empty fields.
        await tester.tap(find.text('Sign out'));
        await tester.pumpAndSettle();

        expect(find.text('Sign in'), findsWidgets);
        expect(find.text('Create optional account'), findsNothing);
        expect(find.text('old@example.com'), findsNothing);
        expect(find.text('Old Name'), findsNothing);
        expect(prefs.getDailyWordIds('2027-01-01'), ['word_001']);
      },
    );
  });

  group('Task 11 auth lifecycle, reset, and multi-account safety', () {
    test('rejects registration when terms are not accepted', () async {
      final fakeRepo = _FakeAuthRepository();
      final prefs = FakePreferencesService();
      addTearDown(fakeRepo.dispose);

      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          firebaseStatusProvider.overrideWithValue(
            const FirebaseInitStatus(state: FirebaseInitState.configured),
          ),
          authRepositoryProvider.overrideWithValue(fakeRepo),
        ],
      );
      addTearDown(container.dispose);

      final created = await container
          .read(authControllerProvider.notifier)
          .registerWithEmail(
            email: 'u@example.com',
            password: 'Password1',
            displayName: 'User',
            acceptedTerms: false,
          );
      expect(created, isFalse);
      expect(
        container.read(authControllerProvider).errorMessage,
        contains('Terms and Conditions'),
      );
      expect(prefs.getTermsAcceptanceJson(), isNull);
    });

    test(
      'forgot password validates email and uses non-enumerating message',
      () async {
        final fakeRepo = _FakeAuthRepository();
        addTearDown(fakeRepo.dispose);

        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(
              FakePreferencesService(),
            ),
            firebaseStatusProvider.overrideWithValue(
              const FirebaseInitStatus(state: FirebaseInitState.configured),
            ),
            authRepositoryProvider.overrideWithValue(fakeRepo),
          ],
        );
        addTearDown(container.dispose);

        final sent = await container
            .read(authControllerProvider.notifier)
            .sendPasswordReset('  person@example.com  ');
        expect(sent, isTrue);
        expect(fakeRepo.lastResetEmail, 'person@example.com');
        expect(
          container.read(authControllerProvider).infoMessage,
          contains('If an account matches'),
        );
      },
    );

    test(
      'stale pending sign-in cannot restore auth state after sign-out',
      () async {
        final fakeRepo = _FakeAuthRepository();
        final signInCompleter = Completer<AuthUserProfile>();
        fakeRepo.pendingSignIn = signInCompleter;
        addTearDown(fakeRepo.dispose);

        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(
              FakePreferencesService(),
            ),
            firebaseStatusProvider.overrideWithValue(
              const FirebaseInitStatus(state: FirebaseInitState.configured),
            ),
            authRepositoryProvider.overrideWithValue(fakeRepo),
          ],
        );
        addTearDown(container.dispose);

        final signInFuture = container
            .read(authControllerProvider.notifier)
            .signInWithEmail(email: 'late@example.com', password: 'Password1');
        await container.read(authControllerProvider.notifier).signOut();

        signInCompleter.complete(
          const AuthUserProfile(uid: 'late_uid', email: 'late@example.com'),
        );
        final result = await signInFuture;
        expect(result, isFalse);
        expect(container.read(authControllerProvider).status, AuthStatus.guest);
        expect(container.read(currentAuthUserProvider), isNull);
      },
    );

    test('migration controller scopes checkpoint strictly by UID across account switch', () async {
      final fakeRepo = _FakeAuthRepository();
      final prefs = FakePreferencesService();
      await prefs.saveMigrationCheckpointJson(
        '{"version":1,"targetUid":"uid_A","status":"completed","completedGroups":["preferences"],"uploadedCounts":{"preferences":1}}',
      );
      addTearDown(fakeRepo.dispose);

      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          firebaseStatusProvider.overrideWithValue(
            const FirebaseInitStatus(state: FirebaseInitState.configured),
          ),
          authRepositoryProvider.overrideWithValue(fakeRepo),
          cloudSyncRepositoryProvider.overrideWithValue(
            const UnconfiguredCloudSyncRepository(),
          ),
        ],
      );
      addTearDown(container.dispose);

      // Guest mode exposes no account migration status.
      expect(
        container.read(migrationControllerProvider).status,
        MigrationStatus.idle,
      );

      // Sign in as uid_A -> sees uid_A completed checkpoint.
      fakeRepo.nextUid = 'uid_A';
      await container
          .read(authControllerProvider.notifier)
          .signInWithEmail(email: 'a@example.com', password: 'Password1');
      expect(
        container.read(migrationControllerProvider).status,
        MigrationStatus.completed,
      );

      // Sign out -> migration state resets cleanly to idle.
      await container.read(authControllerProvider.notifier).signOut();
      expect(
        container.read(migrationControllerProvider).status,
        MigrationStatus.idle,
      );
      expect(container.read(migrationControllerProvider).targetUid, isEmpty);

      // Sign in as uid_B -> must NOT inherit uid_A's completed checkpoint.
      fakeRepo.nextUid = 'uid_B';
      await container
          .read(authControllerProvider.notifier)
          .signInWithEmail(email: 'b@example.com', password: 'Password1');
      expect(
        container.read(migrationControllerProvider).status,
        MigrationStatus.idle,
      );
      expect(container.read(migrationControllerProvider).targetUid, isEmpty);
    });
  });
}
