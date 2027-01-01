import 'dart:async';
import 'dart:convert';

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
import 'package:lexivora/features/practice/application/learning_level_controller.dart';
import 'package:lexivora/features/practice/application/progress_providers.dart';
import 'package:lexivora/features/practice/application/review_providers.dart';
import 'package:lexivora/features/practice/data/local_practice_repository.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/features/practice/domain/review_record.dart';
import 'package:lexivora/features/sync/application/account_hydration_controller.dart';
import 'package:lexivora/features/sync/application/sync_providers.dart';
import 'package:lexivora/features/sync/domain/sync_models.dart';
import 'package:lexivora/shared/providers/app_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../fakes/fake_services.dart';

class _InMemoryAuthRepo implements AuthRepository {
  final _controller = StreamController<AuthUserProfile?>.broadcast();
  AuthUserProfile? _user;

  @override
  bool get isConfigured => true;

  @override
  AuthUserProfile? get currentUser => _user;

  @override
  Stream<AuthUserProfile?> authStateChanges() => _controller.stream;

  void setUser(AuthUserProfile? user) {
    _user = user;
    _controller.add(user);
  }

  @override
  Future<AuthUserProfile> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final profile = AuthUserProfile(
      uid: email.startsWith('a') ? 'uid_A' : 'uid_B',
      email: email,
      displayName: email.startsWith('a') ? 'Alice' : 'Bob',
    );
    setUser(profile);
    return profile;
  }

  @override
  Future<AuthUserProfile> registerWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final profile = AuthUserProfile(
      uid: email.startsWith('a') ? 'uid_A' : 'uid_B',
      email: email,
      displayName: displayName,
    );
    setUser(profile);
    return profile;
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<void> signOut() async {
    setUser(null);
  }

  @override
  Future<AuthUserProfile?> updateDisplayName(String displayName) async => _user;

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async =>
      _user == null ? null : 'fake-token';

  Future<void> dispose() => _controller.close();
}

class _InMemoryCloudRepo implements CloudSyncRepository {
  final Map<String, Map<String, Map<String, Object?>>> docsByUid = {};
  final Map<String, MigrationCheckpoint> checkpointsByUid = {};
  final Map<String, UserSyncSnapshot> snapshotsByUid = {};
  AppFailure? nextFailure;
  int writeBatchCalls = 0;

  @override
  Future<UserSyncSnapshot> fetchRemoteSnapshot(String uid) async {
    if (nextFailure != null) throw nextFailure!;
    return snapshotsByUid[uid] ??
        UserSyncSnapshot(preferences: const SyncedPreferences());
  }

  @override
  Future<void> writeBatch(String uid, List<SyncDocumentWrite> writes) async {
    if (nextFailure != null) throw nextFailure!;
    writeBatchCalls++;
    final bucket = docsByUid.putIfAbsent(uid, () => {});
    for (final w in writes) {
      bucket[w.relativePath] = Map<String, Object?>.from(w.data);
    }
  }

  @override
  Future<void> saveRemoteCheckpoint(
    String uid,
    MigrationCheckpoint checkpoint,
  ) async {
    if (nextFailure != null) throw nextFailure!;
    checkpointsByUid[uid] = checkpoint;
  }

  @override
  Future<MigrationCheckpoint?> fetchRemoteCheckpoint(String uid) async {
    if (nextFailure != null) throw nextFailure!;
    return checkpointsByUid[uid];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Multi-user local data isolation', () {
    test('Guest, User A, and User B maintain completely isolated storage & providers', () async {
      SharedPreferences.setMockInitialValues({});
      final raw = await SharedPreferences.getInstance();
      final authRepo = _InMemoryAuthRepo();
      final cloudRepo = _InMemoryCloudRepo();
      addTearDown(authRepo.dispose);

      final container = ProviderContainer(
        overrides: [
          rawSharedPreferencesProvider.overrideWithValue(raw),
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

      // 1. Enter Guest mode and write guest progress.
      final guestId = await container
          .read(guestSessionProvider.notifier)
          .continueAsGuest();
      expect(guestId, isNotNull);
      await container
          .read(learningLevelProvider.notifier)
          .selectLevel(LearningLevel.beginner);
      final guestPrefs = container.read(preferencesServiceProvider);
      await guestPrefs.saveCompletedWordIds('2027-01-01', ['word_001']);
      await LocalPracticeRepository(preferencesService: guestPrefs)
          .saveReviewRecord(
            ReviewRecord(
              wordId: 'word_001',
              timesReviewed: 2,
              repetitions: 1,
              intervalDays: 1,
              easeFactor: 2.5,
              lapses: 0,
              lastReviewedAt: DateTime.utc(2027, 1, 1, 9),
              nextReviewAt: DateTime.utc(2027, 1, 2, 9),
              lastRating: ReviewRating.good,
            ),
          );

      // 2. Sign in as User A -> must NOT see Guest's review or level.
      authRepo.setUser(
        const AuthUserProfile(uid: 'uid_A', email: 'alice@example.com'),
      );
      await Future<void>.delayed(Duration.zero);
      await container.read(accountHydrationProvider.notifier).retryHydration();

      expect(container.read(activeIdentityProvider)?.key, 'user:uid_A');
      expect(
        container
            .read(preferencesServiceProvider)
            .getCompletedWordIds('2027-01-01'),
        isEmpty,
      );
      final userAReviews = await container.read(reviewRecordsProvider.future);
      expect(userAReviews, isEmpty);

      // Write User A's own progress and level.
      await container
          .read(learningLevelProvider.notifier)
          .selectLevel(LearningLevel.advanced);
      await LocalPracticeRepository(
        preferencesService: container.read(preferencesServiceProvider),
      ).saveReviewRecord(
        ReviewRecord(
          wordId: 'word_201',
          timesReviewed: 3,
          repetitions: 2,
          intervalDays: 4,
          easeFactor: 2.6,
          lapses: 0,
          lastReviewedAt: DateTime.utc(2027, 1, 1, 9),
          nextReviewAt: DateTime.utc(2027, 1, 5, 9),
          lastRating: ReviewRating.easy,
        ),
      );

      // 3. Sign out -> empty scope (`scope__none__`), zero leaked records.
      await container.read(authControllerProvider.notifier).signOut();
      await container.read(guestSessionProvider.notifier).deactivateGuestMode();
      await Future<void>.delayed(Duration.zero);

      expect(container.read(activeIdentityProvider), isNull);
      expect(
        container.read(preferencesServiceProvider).storageScopeKey,
        AppIdentity.emptyScopePrefix,
      );
      expect(await container.read(reviewRecordsProvider.future), isEmpty);

      // 4. Sign in as User B -> must NOT see User A or Guest progress.
      authRepo.setUser(
        const AuthUserProfile(uid: 'uid_B', email: 'bob@example.com'),
      );
      await Future<void>.delayed(Duration.zero);
      await container.read(accountHydrationProvider.notifier).retryHydration();

      expect(container.read(activeIdentityProvider)?.key, 'user:uid_B');
      expect(
        container.read(learningLevelProvider).level,
        isNot(LearningLevel.advanced),
      );
      expect(await container.read(reviewRecordsProvider.future), isEmpty);
      final bStats = await container.read(progressSnapshotProvider.future);
      expect(bStats.flashcardStats.reviewedWords, 0);

      // 5. Switch back to User A -> User A's own progress is intact.
      authRepo.setUser(
        const AuthUserProfile(uid: 'uid_A', email: 'alice@example.com'),
      );
      await Future<void>.delayed(Duration.zero);
      await container.read(accountHydrationProvider.notifier).retryHydration();

      expect(
        container.read(learningLevelProvider).level,
        LearningLevel.advanced,
      );
      final aReviewsAgain = await container.read(reviewRecordsProvider.future);
      expect(aReviewsAgain.keys, ['word_201']);
    });
  });

  group('One-time guest claim & cloud restoration', () {
    test('guest can be claimed by one account only; failure preserves guest; fresh guest created after claim', () async {
      SharedPreferences.setMockInitialValues({});
      final raw = await SharedPreferences.getInstance();
      final authRepo = _InMemoryAuthRepo();
      final cloudRepo = _InMemoryCloudRepo();
      addTearDown(authRepo.dispose);

      final container = ProviderContainer(
        overrides: [
          rawSharedPreferencesProvider.overrideWithValue(raw),
          firebaseStatusProvider.overrideWithValue(
            const FirebaseInitStatus(state: FirebaseInitState.configured),
          ),
          authRepositoryProvider.overrideWithValue(authRepo),
          cloudSyncRepositoryProvider.overrideWithValue(cloudRepo),
          clockProvider.overrideWithValue(() => DateTime(2027, 1, 1, 10, 0)),
        ],
      );
      addTearDown(container.dispose);

      // Create guest progress.
      final guestId = await container
          .read(guestSessionProvider.notifier)
          .continueAsGuest();
      final guestPrefs = SharedPreferencesService(
        raw,
        namespace: AppIdentity.guest(guestId!).namespacePrefix,
      );
      await guestPrefs.saveCompletedWordIds('2027-01-01', ['word_005']);

      // Sign in as User A.
      authRepo.setUser(
        const AuthUserProfile(uid: 'uid_A', email: 'alice@example.com'),
      );
      await Future<void>.delayed(Duration.zero);

      expect(
        container
            .read(accountHydrationProvider.notifier)
            .hasEligibleGuestToMigrate(),
        isTrue,
      );

      // Failure preserves guest data and keeps guest unclaimed.
      cloudRepo.nextFailure = const NetworkFailure('Offline during upload');
      final failed = await container
          .read(accountHydrationProvider.notifier)
          .migrateGuestToAccount(guestId: guestId, uid: 'uid_A');
      expect(failed.success, isFalse);
      expect(
        container.read(identityStoreProvider)!.isGuestClaimed(guestId),
        isFalse,
      );
      expect(guestPrefs.getCompletedWordIds('2027-01-01'), ['word_005']);

      // Retry succeeds, uploads to uid_A, verifies checkpoint, marks claimed.
      cloudRepo.nextFailure = null;
      final succeeded = await container
          .read(accountHydrationProvider.notifier)
          .migrateGuestToAccount(guestId: guestId, uid: 'uid_A');
      expect(succeeded.success, isTrue);
      expect(
        container.read(identityStoreProvider)!.claimedByUid(guestId),
        'uid_A',
      );
      expect(
        cloudRepo.docsByUid['uid_A']?['dailySessions/2027-01-01'],
        isNotNull,
      );
      // Source guest data retained (not destructively wiped).
      expect(guestPrefs.getCompletedWordIds('2027-01-01'), ['word_005']);
      // Guest no longer offered as unclaimed.
      expect(
        container
            .read(accountHydrationProvider.notifier)
            .hasEligibleGuestToMigrate(),
        isFalse,
      );

      // Account B is strictly blocked from claiming the same guest ID.
      final blocked = await container
          .read(accountHydrationProvider.notifier)
          .migrateGuestToAccount(guestId: guestId, uid: 'uid_B');
      expect(blocked.success, isFalse);
      expect(blocked.message, contains('another account'));

      // Starting a new guest creates a brand-new clean guest ID.
      final newGuestId = await container
          .read(guestSessionProvider.notifier)
          .continueAsGuest();
      expect(newGuestId, isNot(guestId));
      final newGuestPrefs = SharedPreferencesService(
        raw,
        namespace: AppIdentity.guest(newGuestId!).namespacePrefix,
      );
      expect(newGuestPrefs.hasMeaningfulLearningData, isFalse);
    });

    test('fresh install restores existing account cloud data and handles cloud failure cleanly', () async {
      SharedPreferences.setMockInitialValues({});
      final raw = await SharedPreferences.getInstance();
      final authRepo = _InMemoryAuthRepo();
      final cloudRepo = _InMemoryCloudRepo();
      addTearDown(authRepo.dispose);

      cloudRepo.snapshotsByUid['uid_A'] = UserSyncSnapshot(
        preferences: SyncedPreferences(
          hasCompletedOnboarding: true,
          displayName: 'Alice Cloud',
          learningLevelKey: 'advanced',
          updatedAt: DateTime.utc(2027, 1, 1, 8),
        ),
        dailySessions: {
          '2027-01-01': DailySessionSnapshot(
            dateKey: '2027-01-01',
            wordIds: ['word_001', 'word_002'],
            completedWordIds: ['word_001'],
          ),
        },
        reviewRecords: {
          'word_001': ReviewRecord(
            wordId: 'word_001',
            timesReviewed: 4,
            repetitions: 3,
            intervalDays: 8,
            easeFactor: 2.5,
            lapses: 0,
            lastReviewedAt: DateTime.utc(2027, 1, 1, 8),
            nextReviewAt: DateTime.utc(2027, 1, 9, 8),
            lastRating: ReviewRating.good,
          ),
        },
      );

      final container = ProviderContainer(
        overrides: [
          rawSharedPreferencesProvider.overrideWithValue(raw),
          firebaseStatusProvider.overrideWithValue(
            const FirebaseInitStatus(state: FirebaseInitState.configured),
          ),
          authRepositoryProvider.overrideWithValue(authRepo),
          cloudSyncRepositoryProvider.overrideWithValue(cloudRepo),
        ],
      );
      addTearDown(container.dispose);

      // Cloud failure reports HydrationStatus.failed without substituting data.
      cloudRepo.nextFailure = const NetworkFailure('No internet connection.');
      authRepo.setUser(
        const AuthUserProfile(uid: 'uid_A', email: 'alice@example.com'),
      );
      await Future<void>.delayed(Duration.zero);
      await container.read(accountHydrationProvider.notifier).retryHydration();
      expect(
        container.read(accountHydrationProvider).status,
        HydrationStatus.failed,
      );

      // Retry restores User A's cloud data into `user:uid_A`.
      cloudRepo.nextFailure = null;
      await container.read(accountHydrationProvider.notifier).retryHydration();
      expect(
        container.read(accountHydrationProvider).status,
        HydrationStatus.ready,
      );
      expect(
        container.read(learningLevelProvider).level,
        LearningLevel.advanced,
      );
      expect(
        container.read(preferencesServiceProvider).displayName,
        'Alice Cloud',
      );
      final restored = await container.read(reviewRecordsProvider.future);
      expect(restored.keys, ['word_001']);
      expect(
        container
            .read(preferencesServiceProvider)
            .getCompletedWordIds('2027-01-01'),
        ['word_001'],
      );
    });
  });

  group('Legacy unscoped data migration', () {
    test('attributes legacy data with checkpoint targetUid strictly to that UID and preserves backup', () async {
      SharedPreferences.setMockInitialValues({
        'onboarding_complete': true,
        'learner_display_name': 'Legacy Owner',
        'learner_level': 'intermediate',
        'daily_completed_2026-12-30': ['word_010'],
        'cloud_migration_state_v1': jsonEncode({
          'version': 1,
          'targetUid': 'uid_owner',
          'status': 'completed',
          'completedGroups': ['preferences'],
          'uploadedCounts': {'preferences': 1},
        }),
      });
      final raw = await SharedPreferences.getInstance();
      final store = AppIdentityStore(raw);

      final result = await LegacyDataMigrationService.migrateIfNeeded(
        prefs: raw,
        identityStore: store,
      );
      expect(result.status, LegacyMigrationStatus.migrated);
      expect(result.attributedIdentityKey, 'user:uid_owner');
      expect(store.readLegacyBackupJson(), isNotNull);

      final ownerPrefs = SharedPreferencesService(
        raw,
        namespace: AppIdentity.authenticated('uid_owner').namespacePrefix,
      );
      final otherPrefs = SharedPreferencesService(
        raw,
        namespace: AppIdentity.authenticated('uid_other').namespacePrefix,
      );
      expect(ownerPrefs.displayName, 'Legacy Owner');
      expect(ownerPrefs.getCompletedWordIds('2026-12-30'), ['word_010']);
      expect(otherPrefs.displayName, isEmpty);
      expect(otherPrefs.getCompletedWordIds('2026-12-30'), isEmpty);

      // Re-running is idempotent.
      final rerun = await LegacyDataMigrationService.migrateIfNeeded(
        prefs: raw,
        identityStore: store,
      );
      expect(rerun.attributedIdentityKey, 'user:uid_owner');
    });

    test('quarantines legacy data when checkpoint JSON is corrupt', () async {
      SharedPreferences.setMockInitialValues({
        'onboarding_complete': true,
        'learner_display_name': 'Ambiguous',
        'cloud_migration_state_v1': '{corrupt-json',
      });
      final raw = await SharedPreferences.getInstance();
      final store = AppIdentityStore(raw);

      final result = await LegacyDataMigrationService.migrateIfNeeded(
        prefs: raw,
        identityStore: store,
      );
      expect(result.status, LegacyMigrationStatus.quarantined);
      expect(store.readLegacyBackupJson(), contains('Ambiguous'));
      expect(store.unclaimedGuestId, isNull);
    });
  });

  group('Auth entry navigation', () {
    testWidgets(
      'fresh launch routes Splash -> AuthEntryScreen with 3 actions and enters Guest cleanly',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final raw = await SharedPreferences.getInstance();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              rawSharedPreferencesProvider.overrideWithValue(raw),
              ttsServiceProvider.overrideWithValue(FakeTtsService()),
              speechRecognitionServiceProvider.overrideWithValue(
                FakeSpeechRecognitionService(),
              ),
            ],
            child: const LexivoraApp(),
          ),
        );
        await tester.pump(AppMotion.splashDelay);
        await tester.pumpAndSettle();

        expect(find.text('ARTICULATION'), findsOneWidget);
        expect(
          find.text('English Vocabulary & Speaking Practice'),
          findsOneWidget,
        );
        expect(find.text('Continue as Guest'), findsOneWidget);
        expect(find.text('Log In'), findsOneWidget);
        expect(find.text('Create Account'), findsOneWidget);

        await tester.tap(find.text('Continue as Guest'));
        await tester.pumpAndSettle();

        // Fresh guest enters onboarding flow.
        expect(find.text('Continue as Guest'), findsNothing);
        final store = AppIdentityStore(raw);
        expect(store.isGuestSessionActive, isTrue);
        expect(store.activeGuestId, isNotNull);
      },
    );
  });
}
