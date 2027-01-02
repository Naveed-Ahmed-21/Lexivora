import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/core/identity/app_identity.dart';
import 'package:lexivora/core/identity/identity_providers.dart';
import 'package:lexivora/core/services/firebase_initializer.dart';
import 'package:lexivora/core/services/preferences_service.dart';
import 'package:lexivora/features/auth/application/auth_providers.dart';
import 'package:lexivora/features/auth/domain/auth_models.dart';
import 'package:lexivora/features/auth/domain/auth_repository.dart';
import 'package:lexivora/features/practice/domain/learning_streak_and_challenge.dart';
import 'package:lexivora/features/practice/domain/review_record.dart';
import 'package:lexivora/features/sync/application/account_hydration_controller.dart';
import 'package:lexivora/features/sync/application/auto_sync_controller.dart';
import 'package:lexivora/features/sync/application/sync_providers.dart';
import 'package:lexivora/features/sync/data/local_snapshot_collector.dart';
import 'package:lexivora/features/sync/domain/sync_models.dart';
import 'package:lexivora/shared/providers/app_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthRepo implements AuthRepository {
  _FakeAuthRepo(this._user);
  AuthUserProfile? _user;

  @override
  bool get isConfigured => true;

  @override
  AuthUserProfile? get currentUser => _user;

  @override
  Stream<AuthUserProfile?> authStateChanges() => const Stream.empty();

  @override
  Future<AuthUserProfile> signInWithEmail({
    required String email,
    required String password,
  }) async => _user!;

  @override
  Future<AuthUserProfile> registerWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async => _user!;

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<void> signOut() async => _user = null;

  @override
  Future<AuthUserProfile?> updateDisplayName(String displayName) async => _user;

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async => 'tok';
}

class _InMemoryCloudRepo implements CloudSyncRepository {
  final Map<String, UserSyncSnapshot> byUid = {};
  final List<(String uid, List<SyncDocumentWrite> writes)> batchCalls = [];
  int fetchCalls = 0;
  bool offline = false;

  @override
  Future<UserSyncSnapshot> fetchRemoteSnapshot(String uid) async {
    fetchCalls++;
    if (offline) {
      throw const NetworkFailure('Offline.');
    }
    return byUid[uid] ??
        UserSyncSnapshot(preferences: const SyncedPreferences());
  }

  @override
  Future<void> writeBatch(String uid, List<SyncDocumentWrite> writes) async {
    if (offline) {
      throw const NetworkFailure('Offline.');
    }
    batchCalls.add((uid, writes));
    // Reflect basic writes in memory so subsequent reads see persisted progress.
    final current =
        byUid[uid] ?? UserSyncSnapshot(preferences: const SyncedPreferences());
    var prefs = current.preferences;
    final sessions = Map<String, DailySessionSnapshot>.from(
      current.dailySessions,
    );
    final reviews = Map<String, ReviewRecord>.from(current.reviewRecords);
    var streak = current.streak;
    for (final w in writes) {
      if (w.relativePath == 'preferences/current') {
        prefs = SyncedPreferences.tryFromMap(w.data) ?? prefs;
      } else if (w.relativePath.startsWith('dailySessions/')) {
        final parsed = DailySessionSnapshot.tryFromMap(w.data);
        if (parsed != null) sessions[parsed.dateKey] = parsed;
      } else if (w.relativePath.startsWith('wordProgress/')) {
        final parsed = ReviewRecord.tryFromMap(w.data);
        if (parsed != null) reviews[parsed.wordId] = parsed;
      } else if (w.relativePath == 'streak/current') {
        streak = LearningStreakState.tryFromMap(w.data) ?? streak;
      }
    }
    byUid[uid] = UserSyncSnapshot(
      preferences: prefs,
      dailySessions: sessions,
      reviewRecords: reviews,
      streak: streak,
    );
  }

  @override
  Future<void> saveRemoteCheckpoint(
    String uid,
    MigrationCheckpoint checkpoint,
  ) async {}

  @override
  Future<MigrationCheckpoint?> fetchRemoteCheckpoint(String uid) async => null;
}

void main() {
  group('Task 29 — AutoSyncController & cross-device restoration', () {
    test('uploads authenticated learning progress automatically and restores it on a fresh second device', () async {
      SharedPreferences.setMockInitialValues({});
      final deviceAPrefs = await SharedPreferences.getInstance();
      final cloud = _InMemoryCloudRepo();
      const alice = AuthUserProfile(uid: 'uid_alice', email: 'a@example.com');

      // Seed Phone A local progress under Alice's UID namespace.
      final alicePrefsA = SharedPreferencesService(
        deviceAPrefs,
        namespace: AppIdentity.authenticated(alice.uid).namespacePrefix,
      );
      await alicePrefsA.saveOnboarding(
        displayName: 'Alice',
        learningFocusKey: 'career',
      );
      await alicePrefsA.saveLearningLevelKey('advanced');
      await alicePrefsA.savePreferredAccentLocale('en-GB');
      await alicePrefsA.saveCompletedWordIds('2027-01-02', [
        'word_001',
        'word_002',
      ]);

      final containerA = ProviderContainer(
        overrides: [
          rawSharedPreferencesProvider.overrideWithValue(deviceAPrefs),
          firebaseStatusProvider.overrideWithValue(
            const FirebaseInitStatus(state: FirebaseInitState.configured),
          ),
          authRepositoryProvider.overrideWithValue(_FakeAuthRepo(alice)),
          cloudSyncRepositoryProvider.overrideWithValue(cloud),
        ],
      );
      addTearDown(containerA.dispose);

      containerA.read(accountHydrationProvider);
      containerA.read(autoSyncProvider);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await containerA.read(autoSyncProvider.notifier).syncNow();

      expect(cloud.batchCalls, isNotEmpty);
      final uploaded = cloud.byUid['uid_alice']!;
      expect(uploaded.preferences.displayName, 'Alice');
      expect(uploaded.preferences.learningLevelKey, 'advanced');
      expect(uploaded.preferences.preferredAccentLocale, 'en-GB');
      expect(
        uploaded.dailySessions['2027-01-02']?.completedWordIds,
        containsAll(['word_001', 'word_002']),
      );

      // Now simulate Phone B (brand-new empty SharedPreferences) logging in as Alice.
      SharedPreferences.setMockInitialValues({});
      final deviceBPrefs = await SharedPreferences.getInstance();
      final containerB = ProviderContainer(
        overrides: [
          rawSharedPreferencesProvider.overrideWithValue(deviceBPrefs),
          firebaseStatusProvider.overrideWithValue(
            const FirebaseInitStatus(state: FirebaseInitState.configured),
          ),
          authRepositoryProvider.overrideWithValue(_FakeAuthRepo(alice)),
          cloudSyncRepositoryProvider.overrideWithValue(cloud),
        ],
      );
      addTearDown(containerB.dispose);

      containerB.read(accountHydrationProvider);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final alicePrefsB = SharedPreferencesService(
        deviceBPrefs,
        namespace: AppIdentity.authenticated(alice.uid).namespacePrefix,
      );
      final restored = await LocalSnapshotCollector(
        preferencesService: alicePrefsB,
      ).collect();
      expect(restored.preferences.displayName, 'Alice');
      expect(restored.preferences.learningLevelKey, 'advanced');
      expect(restored.preferences.preferredAccentLocale, 'en-GB');
      expect(
        restored.dailySessions['2027-01-02']?.completedWordIds,
        containsAll(['word_001', 'word_002']),
      );
    });

    test('never syncs guest accounts and queues offline authenticated changes until resume', () async {
      SharedPreferences.setMockInitialValues({});
      final rawPrefs = await SharedPreferences.getInstance();
      final cloud = _InMemoryCloudRepo();

      // Guest container -> zero remote calls ever.
      final guestContainer = ProviderContainer(
        overrides: [
          rawSharedPreferencesProvider.overrideWithValue(rawPrefs),
          firebaseStatusProvider.overrideWithValue(
            const FirebaseInitStatus(state: FirebaseInitState.configured),
          ),
          authRepositoryProvider.overrideWithValue(_FakeAuthRepo(null)),
          cloudSyncRepositoryProvider.overrideWithValue(cloud),
        ],
      );
      addTearDown(guestContainer.dispose);
      guestContainer.read(autoSyncProvider);
      guestContainer.read(autoSyncProvider.notifier).scheduleSync();
      await guestContainer.read(autoSyncProvider.notifier).syncNow();
      expect(cloud.fetchCalls, 0);
      expect(cloud.batchCalls, isEmpty);

      // Authenticated offline -> preserves pending flag, succeeds on resume.
      const bob = AuthUserProfile(uid: 'uid_bob', email: 'b@example.com');
      final bobPrefs = SharedPreferencesService(
        rawPrefs,
        namespace: AppIdentity.authenticated(bob.uid).namespacePrefix,
      );
      await bobPrefs.saveCompletedWordIds('2027-01-02', ['word_010']);

      final bobContainer = ProviderContainer(
        overrides: [
          rawSharedPreferencesProvider.overrideWithValue(rawPrefs),
          firebaseStatusProvider.overrideWithValue(
            const FirebaseInitStatus(state: FirebaseInitState.configured),
          ),
          authRepositoryProvider.overrideWithValue(_FakeAuthRepo(bob)),
          cloudSyncRepositoryProvider.overrideWithValue(cloud),
        ],
      );
      addTearDown(bobContainer.dispose);

      bobContainer.read(accountHydrationProvider);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      cloud.offline = true;
      bobContainer.read(autoSyncProvider);
      await bobContainer.read(autoSyncProvider.notifier).syncNow();
      expect(bobContainer.read(autoSyncProvider).hasPendingChanges, isTrue);

      // Reconnect and resume -> sync succeeds and clears pending flag.
      cloud.offline = false;
      await bobContainer.read(autoSyncProvider.notifier).syncOnResume();
      expect(bobContainer.read(autoSyncProvider).hasPendingChanges, isFalse);
      expect(
        cloud.byUid['uid_bob']?.dailySessions['2027-01-02']?.completedWordIds,
        ['word_010'],
      );
    });

    test(
      'buildDiffWrites skips unchanged records and avoids redundant writes',
      () {
        final snapshot = UserSyncSnapshot(
          preferences: const SyncedPreferences(
            hasCompletedOnboarding: true,
            displayName: 'Alice',
          ),
          dailySessions: {
            '2027-01-02': DailySessionSnapshot(
              dateKey: '2027-01-02',
              wordIds: const ['w1'],
              completedWordIds: const ['w1'],
            ),
          },
        );
        expect(
          AutoSyncController.buildDiffWrites(
            remote: snapshot,
            merged: snapshot,
          ),
          isEmpty,
        );
      },
    );
  });
}
