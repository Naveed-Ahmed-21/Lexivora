import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/application/auth_providers.dart';
import '../../features/auth/domain/auth_models.dart';
import '../../shared/providers/app_providers.dart';
import 'app_identity.dart';

/// Raw device [SharedPreferences] instance provided at app startup (or in
/// multi-user tests).
final rawSharedPreferencesProvider = Provider<SharedPreferences?>((ref) {
  return null;
});

/// Device-level metadata store for guest IDs, active guest flag, one-time
/// guest claims, and legacy migration status.
final identityStoreProvider = Provider<AppIdentityStore?>((ref) {
  final raw = ref.watch(rawSharedPreferencesProvider);
  if (raw == null) return null;
  return AppIdentityStore(raw, clock: ref.watch(clockProvider));
});

/// Snapshot of the local guest session lifecycle.
class GuestSessionState {
  const GuestSessionState({
    this.isActive = false,
    this.guestId,
    this.unclaimedGuestId,
    this.legacyMigration = LegacyMigrationRecord.none,
  });

  final bool isActive;
  final String? guestId;
  final String? unclaimedGuestId;
  final LegacyMigrationRecord legacyMigration;

  bool get hasUnclaimedGuest =>
      unclaimedGuestId != null && unclaimedGuestId!.isNotEmpty;
}

/// Manages explicit guest mode entry, deactivation, and claim status refresh.
class GuestSessionController extends Notifier<GuestSessionState> {
  @override
  GuestSessionState build() {
    final store = ref.watch(identityStoreProvider);
    if (store == null) return const GuestSessionState();
    final unclaimed = store.unclaimedGuestId;
    final active = store.isGuestSessionActive && unclaimed != null;
    return GuestSessionState(
      isActive: active,
      guestId: active ? unclaimed : null,
      unclaimedGuestId: unclaimed,
      legacyMigration: store.readLegacyMigration(),
    );
  }

  /// Creates or restores a stable unclaimed guest identity and activates guest
  /// mode. Never reuses a claimed guest ID.
  Future<String?> continueAsGuest() async {
    final store = ref.read(identityStoreProvider);
    if (store == null) return null;
    final id = await store.startOrResumeGuestSession();
    state = GuestSessionState(
      isActive: true,
      guestId: id,
      unclaimedGuestId: id,
      legacyMigration: store.readLegacyMigration(),
    );
    return id;
  }

  /// Leaves active guest mode (for example on logout or returning to the auth
  /// entry screen) without deleting the guest's local progress.
  Future<void> deactivateGuestMode() async {
    final store = ref.read(identityStoreProvider);
    if (store == null) {
      state = const GuestSessionState();
      return;
    }
    await store.deactivateGuestSession();
    final unclaimed = store.unclaimedGuestId;
    state = GuestSessionState(
      isActive: false,
      guestId: null,
      unclaimedGuestId: unclaimed,
      legacyMigration: store.readLegacyMigration(),
    );
  }

  /// Re-reads claim metadata after a verified guest-to-account migration.
  void refresh() {
    final store = ref.read(identityStoreProvider);
    if (store == null) {
      state = const GuestSessionState();
      return;
    }
    final unclaimed = store.unclaimedGuestId;
    final active = store.isGuestSessionActive && unclaimed != null;
    state = GuestSessionState(
      isActive: active,
      guestId: active ? unclaimed : null,
      unclaimedGuestId: unclaimed,
      legacyMigration: store.readLegacyMigration(),
    );
  }
}

final guestSessionProvider =
    NotifierProvider<GuestSessionController, GuestSessionState>(
      GuestSessionController.new,
    );

/// Resolves the single currently active [AppIdentity] (`user:<uid>`,
/// `guest:<id>`, or `null` when on the authentication entry screen).
final activeIdentityProvider = Provider<AppIdentity?>((ref) {
  final authState = ref.watch(authControllerProvider);
  if (authState.status == AuthStatus.authenticated && authState.user != null) {
    return AppIdentity.authenticated(authState.user!.uid);
  }
  final guest = ref.watch(guestSessionProvider);
  if (guest.isActive && guest.guestId != null) {
    return AppIdentity.guest(guest.guestId!);
  }
  return null;
});
