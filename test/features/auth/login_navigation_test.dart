import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lexivora/app/app.dart';
import 'package:lexivora/app/router.dart';
import 'package:lexivora/app/theme/app_spacing.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/core/identity/app_identity.dart';
import 'package:lexivora/core/identity/identity_providers.dart';
import 'package:lexivora/core/services/firebase_initializer.dart';
import 'package:lexivora/core/services/preferences_service.dart';
import 'package:lexivora/features/auth/application/auth_providers.dart';
import 'package:lexivora/features/auth/domain/auth_models.dart';
import 'package:lexivora/features/auth/domain/auth_repository.dart';
import 'package:lexivora/features/sync/application/sync_providers.dart';
import 'package:lexivora/features/sync/domain/sync_models.dart';
import 'package:lexivora/shared/providers/app_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../fakes/fake_services.dart';

class _ControllableAuthRepo implements AuthRepository {
  _ControllableAuthRepo({AuthUserProfile? initialUser}) : _user = initialUser;

  final _controller = StreamController<AuthUserProfile?>.broadcast();
  AuthUserProfile? _user;
  AppFailure? nextFailure;
  Completer<AuthUserProfile>? pendingSignIn;
  bool emitNullBeforeSignInResolves = false;
  int signOutCalls = 0;

  @override
  bool get isConfigured => true;

  @override
  AuthUserProfile? get currentUser => _user;

  @override
  Stream<AuthUserProfile?> authStateChanges() => _controller.stream;

  void emitAuthEvent(AuthUserProfile? user) {
    _user = user;
    _controller.add(user);
  }

  @override
  Future<AuthUserProfile> signInWithEmail({
    required String email,
    required String password,
  }) async {
    if (emitNullBeforeSignInResolves) {
      _controller.add(null);
    }
    if (pendingSignIn != null) {
      final profile = await pendingSignIn!.future;
      _user = profile;
      _controller.add(profile);
      return profile;
    }
    if (nextFailure != null) {
      throw nextFailure!;
    }
    final isAlice = email.startsWith('alice');
    final profile = AuthUserProfile(
      uid: isAlice ? 'uid_alice' : 'uid_bob',
      email: email,
      displayName: isAlice ? 'Alice' : 'Bob',
    );
    // Match real Firebase Auth: authStateChanges fires before the Future returns.
    _user = profile;
    _controller.add(profile);
    return profile;
  }

  @override
  Future<AuthUserProfile> registerWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final profile = AuthUserProfile(
      uid: 'uid_registered',
      email: email,
      displayName: displayName,
    );
    _user = profile;
    _controller.add(profile);
    return profile;
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<void> signOut() async {
    signOutCalls++;
    _user = null;
    _controller.add(null);
  }

  @override
  Future<AuthUserProfile?> updateDisplayName(String displayName) async => _user;

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async =>
      _user == null ? null : 'fake-token';

  Future<void> dispose() => _controller.close();
}

class _ControllableCloudRepo implements CloudSyncRepository {
  final Map<String, UserSyncSnapshot> snapshotsByUid = {};
  final Map<String, int> fetchCountsByUid = {};
  Completer<UserSyncSnapshot>? pendingFetch;
  AppFailure? nextFailure;

  @override
  Future<UserSyncSnapshot> fetchRemoteSnapshot(String uid) async {
    fetchCountsByUid[uid] = (fetchCountsByUid[uid] ?? 0) + 1;
    if (pendingFetch != null) {
      return pendingFetch!.future;
    }
    if (nextFailure != null) {
      throw nextFailure!;
    }
    return snapshotsByUid[uid] ??
        UserSyncSnapshot(preferences: const SyncedPreferences());
  }

  @override
  Future<void> writeBatch(String uid, List<SyncDocumentWrite> writes) async {}

  @override
  Future<void> saveRemoteCheckpoint(
    String uid,
    MigrationCheckpoint checkpoint,
  ) async {}

  @override
  Future<MigrationCheckpoint?> fetchRemoteCheckpoint(String uid) async => null;
}

Future<ProviderContainer> _pumpApp(
  WidgetTester tester, {
  required SharedPreferences rawPrefs,
  required _ControllableAuthRepo authRepo,
  required _ControllableCloudRepo cloudRepo,
}) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final container = ProviderContainer(
    overrides: [
      rawSharedPreferencesProvider.overrideWithValue(rawPrefs),
      firebaseStatusProvider.overrideWithValue(
        const FirebaseInitStatus(state: FirebaseInitState.configured),
      ),
      authRepositoryProvider.overrideWithValue(authRepo),
      cloudSyncRepositoryProvider.overrideWithValue(cloudRepo),
      ttsServiceProvider.overrideWithValue(FakeTtsService()),
      speechRecognitionServiceProvider.overrideWithValue(
        FakeSpeechRecognitionService(),
      ),
      clockProvider.overrideWithValue(() => DateTime(2027, 1, 2, 10, 0)),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const LexivoraApp()),
  );
  await tester.pump(AppMotion.splashDelay);
  await tester.pumpAndSettle();
  return container;
}

Future<void> _submitLoginForm(
  WidgetTester tester, {
  required String email,
  required String password,
}) async {
  final fields = find.byType(TextFormField);
  await tester.enterText(fields.at(0), email);
  await tester.enterText(fields.at(1), password);
  await tester.ensureVisible(find.widgetWithText(ElevatedButton, 'Sign in'));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(ElevatedButton, 'Sign in'));
}

String _topPath(GoRouter router) =>
    router.routerDelegate.currentConfiguration.last.matchedLocation;

UserSyncSnapshot _userSnapshot(String name, String levelKey) =>
    UserSyncSnapshot(
      preferences: SyncedPreferences(
        hasCompletedOnboarding: true,
        displayName: name,
        learningLevelKey: levelKey,
        updatedAt: DateTime.utc(2027, 1, 2, 8),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Task 14 — authenticated login navigation', () {
    testWidgets(
      'Case A: fresh email/password login navigates straight to Today and '
      'replaces the auth stack',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final rawPrefs = await SharedPreferences.getInstance();
        final authRepo = _ControllableAuthRepo();
        final cloudRepo = _ControllableCloudRepo()
          ..snapshotsByUid['uid_alice'] = _userSnapshot('Alice', 'advanced');
        addTearDown(authRepo.dispose);

        final container = await _pumpApp(
          tester,
          rawPrefs: rawPrefs,
          authRepo: authRepo,
          cloudRepo: cloudRepo,
        );

        expect(find.text('Log In'), findsOneWidget);
        await tester.tap(find.text('Log In'));
        await tester.pumpAndSettle();

        await _submitLoginForm(
          tester,
          email: 'alice@example.com',
          password: 'Password123',
        );
        await tester.pumpAndSettle();

        final router = container.read(appRouterProvider);
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.today,
        );
        expect(find.text('Today for Alice'), findsOneWidget);
        expect(find.text('Account & cloud sync'), findsNothing);
        expect(router.canPop(), isFalse);
        expect(container.read(authControllerProvider).isSignedIn, isTrue);
        // Hydration must run once (not cancel & restart on infoMessage update).
        expect(cloudRepo.fetchCountsByUid['uid_alice'], 1);
      },
    );

    testWidgets(
      'Case B & D: logout returns to AuthEntry and signing in as a different '
      'account navigates to Today with that account data only',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final rawPrefs = await SharedPreferences.getInstance();
        final authRepo = _ControllableAuthRepo();
        final cloudRepo = _ControllableCloudRepo()
          ..snapshotsByUid['uid_alice'] = _userSnapshot('Alice', 'advanced')
          ..snapshotsByUid['uid_bob'] = _userSnapshot('Bob', 'beginner');
        addTearDown(authRepo.dispose);

        final container = await _pumpApp(
          tester,
          rawPrefs: rawPrefs,
          authRepo: authRepo,
          cloudRepo: cloudRepo,
        );

        // Sign in as Alice -> lands on Today for Alice.
        await tester.tap(find.text('Log In'));
        await tester.pumpAndSettle();
        await _submitLoginForm(
          tester,
          email: 'alice@example.com',
          password: 'Password123',
        );
        await tester.pumpAndSettle();
        expect(find.text('Today for Alice'), findsOneWidget);

        // Open Account via router and sign out -> lands on AuthEntry.
        final router = container.read(appRouterProvider);
        router.push(AppRoutes.account);
        await tester.pumpAndSettle();
        expect(find.text('Account & cloud sync'), findsOneWidget);

        await tester.ensureVisible(find.text('Sign out'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sign out'));
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.authEntry,
        );
        expect(container.read(authControllerProvider).isSignedIn, isFalse);

        // Sign in as Bob -> navigates to Today for Bob, zero Alice leakage.
        await tester.tap(find.text('Log In'));
        await tester.pumpAndSettle();
        await _submitLoginForm(
          tester,
          email: 'bob@example.com',
          password: 'Password456',
        );
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.today,
        );
        expect(find.text('Today for Bob'), findsOneWidget);
        expect(find.text('Today for Alice'), findsNothing);
        expect(container.read(activeIdentityProvider)?.key, 'user:uid_bob');
      },
    );

    testWidgets('Case C: guest login continues directly to onboarding with isolated guest '
        'identity', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final rawPrefs = await SharedPreferences.getInstance();
      final authRepo = _ControllableAuthRepo();
      final cloudRepo = _ControllableCloudRepo();
      addTearDown(authRepo.dispose);

      final container = await _pumpApp(
        tester,
        rawPrefs: rawPrefs,
        authRepo: authRepo,
        cloudRepo: cloudRepo,
      );

      await tester.tap(find.text('Continue as Guest'));
      await tester.pumpAndSettle();

      final router = container.read(appRouterProvider);
      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        AppRoutes.onboarding,
      );
      expect(container.read(activeIdentityProvider)?.isGuest, isTrue);
      expect(container.read(authControllerProvider).isSignedIn, isFalse);
    });

    testWidgets(
      'Case E: app restart with persisted authenticated session opens Today '
      'directly and displays restored user data',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final rawPrefs = await SharedPreferences.getInstance();
        final authRepo = _ControllableAuthRepo(
          initialUser: const AuthUserProfile(
            uid: 'uid_alice',
            email: 'alice@example.com',
            displayName: 'Alice',
          ),
        );
        final cloudRepo = _ControllableCloudRepo()
          ..snapshotsByUid['uid_alice'] = _userSnapshot('Alice', 'advanced');
        addTearDown(authRepo.dispose);

        final container = await _pumpApp(
          tester,
          rawPrefs: rawPrefs,
          authRepo: authRepo,
          cloudRepo: cloudRepo,
        );

        final router = container.read(appRouterProvider);
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.today,
        );
        expect(find.text('Today for Alice'), findsOneWidget);
      },
    );

    testWidgets(
      'Case F: invalid login shows error, stays on login form, and subsequent '
      'valid login navigates cleanly to Today',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final rawPrefs = await SharedPreferences.getInstance();
        final authRepo = _ControllableAuthRepo()
          ..nextFailure = const AuthFailure('Incorrect email or password.');
        final cloudRepo = _ControllableCloudRepo()
          ..snapshotsByUid['uid_alice'] = _userSnapshot(
            'Alice',
            'intermediate',
          );
        addTearDown(authRepo.dispose);

        final container = await _pumpApp(
          tester,
          rawPrefs: rawPrefs,
          authRepo: authRepo,
          cloudRepo: cloudRepo,
        );

        await tester.tap(find.text('Log In'));
        await tester.pumpAndSettle();

        await _submitLoginForm(
          tester,
          email: 'alice@example.com',
          password: 'wrong',
        );
        await tester.pumpAndSettle();

        final router = container.read(appRouterProvider);
        expect(_topPath(router), AppRoutes.account);
        expect(find.text('Incorrect email or password.'), findsOneWidget);
        expect(container.read(authControllerProvider).isSignedIn, isFalse);

        // Retry with valid credentials.
        authRepo.nextFailure = null;
        await _submitLoginForm(
          tester,
          email: 'alice@example.com',
          password: 'Password123',
        );
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.today,
        );
        expect(find.text('Today for Alice'), findsOneWidget);
      },
    );

    testWidgets(
      'Case G: slow auth and slow hydration keep loading state without loop '
      'and navigate to Today once ready',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final rawPrefs = await SharedPreferences.getInstance();
        final authCompleter = Completer<AuthUserProfile>();
        final fetchCompleter = Completer<UserSyncSnapshot>();
        final authRepo = _ControllableAuthRepo()
          ..pendingSignIn = authCompleter
          ..emitNullBeforeSignInResolves = true;
        final cloudRepo = _ControllableCloudRepo()
          ..pendingFetch = fetchCompleter;
        addTearDown(authRepo.dispose);

        final container = await _pumpApp(
          tester,
          rawPrefs: rawPrefs,
          authRepo: authRepo,
          cloudRepo: cloudRepo,
        );

        await tester.tap(find.text('Log In'));
        await tester.pumpAndSettle();
        await _submitLoginForm(
          tester,
          email: 'alice@example.com',
          password: 'Password123',
        );
        await tester.pump();

        // While auth is pending (even after a stale null auth event), isBusy
        // remains true and we stay on the login form.
        final router = container.read(appRouterProvider);
        expect(container.read(authControllerProvider).isBusy, isTrue);
        expect(_topPath(router), AppRoutes.account);

        // Complete auth -> hydration begins and UI shows loading state.
        authCompleter.complete(
          const AuthUserProfile(
            uid: 'uid_alice',
            email: 'alice@example.com',
            displayName: 'Alice',
          ),
        );
        await tester.pump();
        await tester.pump();

        expect(find.text('Restoring your cloud progress...'), findsOneWidget);
        expect(_topPath(router), AppRoutes.account);

        // Complete hydration -> single transition to Today.
        fetchCompleter.complete(_userSnapshot('Alice', 'advanced'));
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.today,
        );
        expect(find.text('Today for Alice'), findsOneWidget);
        expect(cloudRepo.fetchCountsByUid['uid_alice'], 1);
      },
    );

    testWidgets(
      'preserves explicit unclaimed guest merge prompt instead of skipping or '
      'auto-merging on login',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final rawPrefs = await SharedPreferences.getInstance();
        final store = AppIdentityStore(rawPrefs);
        final guestId = await store.startOrResumeGuestSession();
        final guestPrefs = SharedPreferencesService(
          rawPrefs,
          namespace: AppIdentity.guest(guestId).namespacePrefix,
        );
        await guestPrefs.saveCompletedWordIds('2027-01-02', ['word_001']);
        await store.deactivateGuestSession();

        final authRepo = _ControllableAuthRepo();
        final cloudRepo = _ControllableCloudRepo()
          ..snapshotsByUid['uid_alice'] = _userSnapshot('Alice', 'advanced');
        addTearDown(authRepo.dispose);

        final container = await _pumpApp(
          tester,
          rawPrefs: rawPrefs,
          authRepo: authRepo,
          cloudRepo: cloudRepo,
        );

        await tester.tap(find.text('Log In'));
        await tester.pumpAndSettle();
        await _submitLoginForm(
          tester,
          email: 'alice@example.com',
          password: 'Password123',
        );
        await tester.pumpAndSettle();

        final router = container.read(appRouterProvider);
        expect(_topPath(router), AppRoutes.account);
        expect(find.text('Unclaimed guest progress found'), findsOneWidget);
        expect(find.text('Merge guest progress into account'), findsOneWidget);
        expect(store.isGuestClaimed(guestId), isFalse);

        // Pressing Back from Account while signed in must route to Today, NOT
        // pop back onto the AuthEntry login screen.
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.today,
        );
        expect(find.text('Today for Alice'), findsOneWidget);
        expect(find.text('Continue as Guest'), findsNothing);
      },
    );

    testWidgets(
      'guest logout followed by existing account login routes to MainShell '
      'and clears active guest flag',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final rawPrefs = await SharedPreferences.getInstance();
        final authRepo = _ControllableAuthRepo();
        final cloudRepo = _ControllableCloudRepo()
          ..snapshotsByUid['uid_alice'] = _userSnapshot('Alice', 'advanced');
        addTearDown(authRepo.dispose);

        final container = await _pumpApp(
          tester,
          rawPrefs: rawPrefs,
          authRepo: authRepo,
          cloudRepo: cloudRepo,
        );

        // Enter guest mode and finish onboarding.
        await tester.tap(find.text('Continue as Guest'));
        await tester.pumpAndSettle();
        expect(container.read(guestSessionProvider).isActive, isTrue);

        // Leave guest mode -> back to AuthEntry.
        await container
            .read(guestSessionProvider.notifier)
            .deactivateGuestMode();
        final router = container.read(appRouterProvider);
        router.go(AppRoutes.authEntry);
        await tester.pumpAndSettle();
        expect(find.text('Log In'), findsOneWidget);

        // Log into existing account -> goes straight to Today (MainShell).
        await tester.tap(find.text('Log In'));
        await tester.pumpAndSettle();
        await _submitLoginForm(
          tester,
          email: 'alice@example.com',
          password: 'Password123',
        );
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.today,
        );
        expect(find.text('Today for Alice'), findsOneWidget);
        expect(container.read(guestSessionProvider).isActive, isFalse);
        expect(container.read(activeIdentityProvider)?.key, 'user:uid_alice');
      },
    );

    testWidgets(
      'transient auth stream error while signed in does not downgrade session '
      'or kick user back to AuthEntry',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final rawPrefs = await SharedPreferences.getInstance();
        final authRepo = _ControllableAuthRepo();
        final cloudRepo = _ControllableCloudRepo()
          ..snapshotsByUid['uid_alice'] = _userSnapshot('Alice', 'advanced');
        addTearDown(authRepo.dispose);

        final container = await _pumpApp(
          tester,
          rawPrefs: rawPrefs,
          authRepo: authRepo,
          cloudRepo: cloudRepo,
        );

        await tester.tap(find.text('Log In'));
        await tester.pumpAndSettle();
        await _submitLoginForm(
          tester,
          email: 'alice@example.com',
          password: 'Password123',
        );
        await tester.pumpAndSettle();

        authRepo._controller.addError(Exception('transient network blip'));
        await tester.pumpAndSettle();

        expect(container.read(authControllerProvider).isSignedIn, isTrue);
        expect(container.read(activeIdentityProvider)?.key, 'user:uid_alice');
        expect(
          container
              .read(appRouterProvider)
              .routerDelegate
              .currentConfiguration
              .uri
              .path,
          AppRoutes.today,
        );
      },
    );
  });
}
