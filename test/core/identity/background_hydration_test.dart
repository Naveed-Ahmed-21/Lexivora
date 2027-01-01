import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/app/app.dart';
import 'package:lexivora/app/theme/app_spacing.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/core/identity/app_identity.dart';
import 'package:lexivora/core/identity/identity_providers.dart';
import 'package:lexivora/core/services/firebase_initializer.dart';
import 'package:lexivora/core/services/preferences_service.dart';
import 'package:lexivora/features/auth/application/auth_providers.dart';
import 'package:lexivora/features/auth/domain/auth_models.dart';
import 'package:lexivora/features/auth/domain/auth_repository.dart';
import 'package:lexivora/features/sync/application/account_hydration_controller.dart';
import 'package:lexivora/features/sync/application/sync_providers.dart';
import 'package:lexivora/features/sync/domain/sync_models.dart';
import 'package:lexivora/shared/providers/app_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../fakes/fake_services.dart';

class _PersistedAuthRepo implements AuthRepository {
  _PersistedAuthRepo(this._user);

  final AuthUserProfile? _user;
  final _controller = StreamController<AuthUserProfile?>.broadcast();

  @override
  bool get isConfigured => true;

  @override
  AuthUserProfile? get currentUser => _user;

  @override
  Stream<AuthUserProfile?> authStateChanges() => _controller.stream;

  @override
  Future<AuthUserProfile> signInWithEmail({
    required String email,
    required String password,
  }) => throw UnimplementedError();

  @override
  Future<AuthUserProfile> registerWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) => throw UnimplementedError();

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<void> signOut() async {
    _controller.add(null);
  }

  @override
  Future<AuthUserProfile?> updateDisplayName(String displayName) async => _user;

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async => 'token';

  Future<void> dispose() => _controller.close();
}

class _DelayedCloudRepo implements CloudSyncRepository {
  Completer<UserSyncSnapshot>? pending;
  AppFailure? nextFailure;
  UserSyncSnapshot nextSnapshot = UserSyncSnapshot(
    preferences: const SyncedPreferences(),
  );

  @override
  Future<UserSyncSnapshot> fetchRemoteSnapshot(String uid) async {
    if (pending != null) return pending!.future;
    if (nextFailure != null) throw nextFailure!;
    return nextSnapshot;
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Issue B — non-blocking background hydration on cold start', () {
    testWidgets(
      'returning authenticated user sees cached Today immediately while cloud '
      'sync runs in the background',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({});
        final rawPrefs = await SharedPreferences.getInstance();
        final userPrefs = SharedPreferencesService(
          rawPrefs,
          namespace: AppIdentity.authenticated('uid_alice').namespacePrefix,
        );
        await userPrefs.saveOnboarding(
          displayName: 'Alice',
          learningFocusKey: 'everyday',
        );
        await userPrefs.saveCompletedWordIds('2027-01-01', ['word_001']);

        final fetchCompleter = Completer<UserSyncSnapshot>();
        final authRepo = _PersistedAuthRepo(
          const AuthUserProfile(
            uid: 'uid_alice',
            email: 'alice@example.com',
            displayName: 'Alice',
          ),
        );
        final cloudRepo = _DelayedCloudRepo()..pending = fetchCompleter;
        addTearDown(authRepo.dispose);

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
            clockProvider.overrideWithValue(() => DateTime(2027, 1, 1, 10, 0)),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const LexivoraApp(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(AppMotion.splashDelay);
        await tester.pump();
        await tester.pump();

        // Must NOT block on full-screen spinner when local UID cache exists.
        expect(find.text('Restoring your account progress'), findsNothing);
        expect(find.text('Today for Alice'), findsOneWidget);
        expect(find.text('Syncing cloud progress…'), findsOneWidget);
        expect(
          container.read(accountHydrationProvider).isSyncingInBackground,
          isTrue,
        );

        // Complete background cloud fetch -> spinner disappears smoothly.
        fetchCompleter.complete(
          UserSyncSnapshot(
            preferences: SyncedPreferences(
              hasCompletedOnboarding: true,
              displayName: 'Alice',
              updatedAt: DateTime.utc(2027, 1, 1, 9),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Syncing cloud progress…'), findsNothing);
        expect(find.text('Today for Alice'), findsOneWidget);
        expect(
          container.read(accountHydrationProvider).isSyncingInBackground,
          isFalse,
        );
      },
    );

    testWidgets(
      'background cloud sync failure keeps local Today progress visible with '
      'non-blocking Retry banner',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({});
        final rawPrefs = await SharedPreferences.getInstance();
        final userPrefs = SharedPreferencesService(
          rawPrefs,
          namespace: AppIdentity.authenticated('uid_alice').namespacePrefix,
        );
        await userPrefs.saveOnboarding(
          displayName: 'Alice',
          learningFocusKey: 'everyday',
        );
        await userPrefs.saveCompletedWordIds('2027-01-01', ['word_001']);

        final authRepo = _PersistedAuthRepo(
          const AuthUserProfile(uid: 'uid_alice', email: 'alice@example.com'),
        );
        final cloudRepo = _DelayedCloudRepo()
          ..nextFailure = const NetworkFailure('Offline.');
        addTearDown(authRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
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
              clockProvider.overrideWithValue(
                () => DateTime(2027, 1, 1, 10, 0),
              ),
            ],
            child: const LexivoraApp(),
          ),
        );
        await tester.pump(AppMotion.splashDelay);
        await tester.pumpAndSettle();

        expect(find.text('Today for Alice'), findsOneWidget);
        expect(
          find.text('Showing saved progress · Cloud sync offline'),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);

        // Retry succeeds -> banner clears cleanly.
        cloudRepo.nextFailure = null;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(
          find.text('Showing saved progress · Cloud sync offline'),
          findsNothing,
        );
      },
    );

    testWidgets(
      'account with zero local cache still blocks on restoration and never '
      'displays another account cache',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({});
        final rawPrefs = await SharedPreferences.getInstance();
        // Seed Alice's namespace ONLY.
        final alicePrefs = SharedPreferencesService(
          rawPrefs,
          namespace: AppIdentity.authenticated('uid_alice').namespacePrefix,
        );
        await alicePrefs.saveOnboarding(
          displayName: 'Alice',
          learningFocusKey: 'everyday',
        );
        await alicePrefs.saveCompletedWordIds('2027-01-01', ['word_001']);

        // Sign in as Bob (empty namespace on this device).
        final fetchCompleter = Completer<UserSyncSnapshot>();
        final authRepo = _PersistedAuthRepo(
          const AuthUserProfile(uid: 'uid_bob', email: 'bob@example.com'),
        );
        final cloudRepo = _DelayedCloudRepo()..pending = fetchCompleter;
        addTearDown(authRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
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
              clockProvider.overrideWithValue(
                () => DateTime(2027, 1, 1, 10, 0),
              ),
            ],
            child: const LexivoraApp(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(AppMotion.splashDelay);
        await tester.pump();
        await tester.pump();

        expect(find.text('Restoring your account progress'), findsOneWidget);
        expect(find.text('Today for Alice'), findsNothing);

        fetchCompleter.complete(
          UserSyncSnapshot(
            preferences: SyncedPreferences(
              hasCompletedOnboarding: true,
              displayName: 'Bob',
              updatedAt: DateTime.utc(2027, 1, 1, 9),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Today for Bob'), findsOneWidget);
        expect(find.text('Today for Alice'), findsNothing);
      },
    );
  });
}
