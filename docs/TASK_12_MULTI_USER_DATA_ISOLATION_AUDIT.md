# Task 12 — Multi-User Data Isolation & Migration Audit

## 1. Root cause of cross-account local data sharing

Prior to Task 12, all local persistence repositories read and wrote through a single un-namespaced `SharedPreferencesService` instance (`preferencesServiceProvider`). Every key (`onboarding_complete`, `learner_display_name`, `learner_level`, `daily_words_*`, `daily_completed_*`, `practice_review_records_v1`, `practice_attempts_v1`, `speaking_attempts_v1`, `vocabulary_exposure_v1`, `learning_streak_v1`, `thirty_day_challenge_v1`, `weekly_challenge_v1`, `achievements_v1`, `placement_assessment_v1`, `preferred_meaning_language`, `preferred_accent_locale`, `preferred_tts_voice_*`, `dismissed_recommendations_v1`, `cloud_migration_state_v1`, `preferences_updated_at_v1`) was stored globally on the device.

As a result:
- Signing out and signing in as a second account read the first account's local data.
- Guest progress bled across every signed-in account.
- Reinstalling and signing into an existing account did not automatically hydrate that account's cloud snapshot before rendering `Today`.
- No SQLite/Drift database or file-based user store exists in Lexivora; 100% of local user persistence flows through `PreferencesService`.

## 2. Identity & ownership model

`AppIdentity` (`lib/core/identity/app_identity.dart`) defines two independent, non-email identity types plus an isolated empty scope:

| State | Canonical Key | SharedPreferences Namespace Prefix |
| --- | --- | --- |
| Guest | `guest:<stable-guest-id>` | `scope__guest_<safeId>__` |
| Authenticated | `user:<uid>` | `scope__user_<safeUid>__` |
| Logged out / Auth entry | `null` | `scope__none__` (empty isolated scope) |

Device-level metadata (never learner content) is stored separately by `AppIdentityStore`:
- `lexivora_meta_active_guest_id_v1` — stable generated guest ID (cleared only when claimed)
- `lexivora_meta_guest_session_active_v1` — whether guest mode is currently active
- `lexivora_meta_guest_claims_v1` — JSON audit map of one-time guest claims (`guestId → claimedByUid, claimedAt, verified, recordCounts`)
- `lexivora_meta_legacy_migration_v1` — status of one-time legacy unscoped migration (`none | migrated | quarantined`)
- `lexivora_meta_legacy_backup_v1` — recoverable JSON copy of detected legacy keys (never deleted)
- `legal_terms_acceptance_v1` — UID-scoped Terms acceptance records (`version`, `acceptedAt`)

## 3. Reactive provider scoping

- `rawSharedPreferencesProvider` provides the raw `SharedPreferences` instance in `main.dart`.
- `activeIdentityProvider` watches `authControllerProvider` and `guestSessionProvider`.
- `preferencesServiceProvider` watches `activeIdentityProvider` and returns a `SharedPreferencesService` scoped to that identity's `namespacePrefix`.
- Every user-specific repository, controller, analytics provider, review queue, streak/challenge provider, exposure tracker, and onboarding provider already watches `preferencesServiceProvider`, so switching identities immediately swaps the entire local data layer and invalidates stale state.

## 4. Guest lifecycle & one-time claim

- Choosing **Continue as Guest** creates or restores a stable unclaimed guest ID without regenerating on restart.
- Guest data is **never** automatically merged on login or registration.
- When an unclaimed guest identity contains meaningful learning data, `AccountScreen` displays an explicit confirmation dialog before migrating.
- `AccountHydrationController.migrateGuestToAccount`:
  1. Verifies the guest ID has not already been claimed by another account.
  2. Merges `guest:<id>` + `user:<uid>` + remote cloud snapshot deterministically via `SyncConflictResolver`.
  3. Uploads writes under `users/{uid}/...` in chunked batches.
  4. Writes and reads back the remote checkpoint for `uid` to verify success.
  5. Writes the merged snapshot into `user:<uid>` locally.
  6. Marks the guest ID permanently claimed **only after verified success**, retiring the active guest session while preserving source guest records for auditability.
  7. Blocks any second account from claiming the same guest ID.
- On failure, the guest remains unclaimed with all source records intact for retry.
- Starting guest mode again after a claim allocates a fresh guest ID with empty progress.

## 5. Cloud data restoration & hydration state

`AccountHydrationController` tracks explicit `HydrationStatus` (`idle`, `authLoading`, `dataLoading`, `ready`, `failed`):
- On login, cold launch with a restored session, or fresh reinstall, `TodayScreen` shows a loading screen during `dataLoading` and a retry screen on `failed` — never stale or another user's local progress.
- Cloud snapshots are merged strictly with the owning UID's local cache (`user:<uid>`).
- Stale async hydration responses from a signed-out or superseded UID are discarded via generation + UID checks.

## 6. Authentication entry & logout routing

- `AuthEntryScreen` (`/auth`) appears on first launch (when no guest or authenticated session is active), after logout, and when leaving guest mode.
- Displays `LEXIVORA`, `"Your journey to better English starts here."`, **Continue as Guest**, **Log In**, **Create Account**, and clickable legal links.
- Logout from both `AccountScreen` and `SettingsScreen` clears auth state, deactivates guest mode, invalidates pending async operations, switches active scope to `scope__none__`, preserves cloud backup, and replaces the navigation stack via `context.go(AppRoutes.authEntry)`.

## 7. Legacy unscoped data migration

`LegacyDataMigrationService.migrateIfNeeded` runs idempotently at launch before `runApp`:
- Detects legacy unscoped keys from earlier versions.
- Saves a recoverable JSON backup under `lexivora_meta_legacy_backup_v1` (original keys are never deleted).
- If legacy `cloud_migration_state_v1` contains a valid `targetUid`, copies legacy keys strictly into `user:<targetUid>`.
- Otherwise copies legacy keys into a stable unclaimed guest identity.
- If the legacy checkpoint JSON is corrupt or copy fails, marks status `quarantined` with the backup preserved and never assigns the data to an arbitrary account.

## 8. Cloud ownership & security rules audit

- `firestore.rules` already enforces strict owner-only access (`request.auth != null && request.auth.uid == uid`) across `users/{uid}` and every subcollection, with default deny everywhere else.
- No guest access to private user cloud paths is permitted.
- No security-rule changes were required.

## 9. Remaining limitations

- Email link launching (`mailto:`) on `TermsScreen` copies `naveedahmedk06@gmail.com` to clipboard with confirmation instead of launching an external mail client (avoids adding an extra dependency).
- Automated in-app account/cloud-data deletion is not yet implemented; deletion requests are handled via the contact email listed in Privacy Policy / Terms.
- Live multi-account reinstall testing with disposable accounts was not executed against the user's personal signed-in Moto G54 session to protect existing user data.

