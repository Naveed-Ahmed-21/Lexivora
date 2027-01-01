import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/providers/app_providers.dart';
import '../../auth/application/auth_providers.dart';
import '../data/firestore_sync_repository.dart';
import '../data/local_snapshot_collector.dart';
import '../domain/sync_models.dart';
import 'guest_migration_service.dart';

final cloudSyncRepositoryProvider = Provider<CloudSyncRepository>((ref) {
  final firebaseStatus = ref.watch(firebaseStatusProvider);
  if (!firebaseStatus.isConfigured) {
    return const UnconfiguredCloudSyncRepository();
  }
  return FirestoreSyncRepository();
});

final localSnapshotCollectorProvider = Provider<LocalSnapshotCollector>((ref) {
  final prefs = ref.watch(preferencesServiceProvider);
  return LocalSnapshotCollector(preferencesService: prefs);
});

final guestMigrationServiceProvider = Provider<GuestMigrationService>((ref) {
  return GuestMigrationService(
    localCollector: ref.watch(localSnapshotCollectorProvider),
    cloudRepository: ref.watch(cloudSyncRepositoryProvider),
    clock: ref.watch(clockProvider),
  );
});

/// Exposes the persisted guest-to-account migration checkpoint and runs safe,
/// resumable migrations on explicit user request.
///
/// State is strictly scoped to the currently authenticated UID so signing out
/// or switching accounts never displays another account's progress or status.
class MigrationController extends Notifier<MigrationCheckpoint> {
  int _migrationGeneration = 0;

  @override
  MigrationCheckpoint build() {
    ref.onDispose(() => _migrationGeneration++);
    final currentUser = ref.watch(currentAuthUserProvider);
    final persisted = ref.watch(guestMigrationServiceProvider).readCheckpoint();
    if (currentUser == null || persisted.targetUid != currentUser.uid) {
      return MigrationCheckpoint.empty;
    }
    return persisted;
  }

  /// Clears in-memory migration progress, loading indicators, and temporary
  /// errors and invalidates any in-flight migration callback.
  void resetForSignOut() {
    _migrationGeneration++;
    state = MigrationCheckpoint.empty;
  }

  Future<MigrationCheckpoint> runMigration({
    required String uid,
    bool forceFullResync = false,
  }) async {
    final normalizedUid = uid.trim();
    final gen = ++_migrationGeneration;
    final resetProgress =
        forceFullResync ||
        state.targetUid != normalizedUid ||
        state.status == MigrationStatus.completed;
    state = state.copyWith(
      targetUid: normalizedUid,
      status: MigrationStatus.inProgress,
      completedGroups: resetProgress ? const {} : state.completedGroups,
      clearError: true,
    );
    final result = await ref
        .read(guestMigrationServiceProvider)
        .migrateForUser(uid: normalizedUid, forceFullResync: forceFullResync);
    // Discard stale results if the user signed out or switched accounts while
    // this migration was running.
    if (!ref.mounted ||
        gen != _migrationGeneration ||
        ref.read(currentAuthUserProvider)?.uid != normalizedUid) {
      return result;
    }
    state = result;
    return result;
  }
}

final migrationControllerProvider =
    NotifierProvider<MigrationController, MigrationCheckpoint>(
      MigrationController.new,
    );
