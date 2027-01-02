import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/date_key.dart';
import '../../../shared/providers/app_providers.dart';
import '../../practice/application/achievement_providers.dart';
import '../../practice/application/review_providers.dart';
import '../../practice/application/streak_challenge_providers.dart';
import '../../practice/domain/learning_streak_and_challenge.dart';
import '../../practice/domain/review_record.dart';
import '../../speaking/application/speaking_providers.dart';
import '../../vocabulary/application/vocabulary_providers.dart';
import '../data/fcm_service.dart';
import '../data/local_notification_repository.dart';
import '../data/local_notification_service.dart';
import '../domain/notification_models.dart';
import '../domain/notification_repository.dart';
import '../domain/notification_scheduler.dart';

/// Injectable platform notification service provider.
final notificationServiceProvider = Provider<NotificationService>((ref) {
  return FlutterLocalNotificationService();
});

/// Injectable optional Firebase Cloud Messaging (FCM) client service provider.
final pushMessagingServiceProvider = Provider<PushMessagingService>((ref) {
  final service = FirebasePushMessagingService();
  ref.onDispose(() {
    unawaited(service.dispose());
  });
  return service;
});

/// Identity-scoped notification preferences repository.
final notificationRepositoryProvider = Provider<NotificationRepository>((ref) {
  final prefs = ref.watch(preferencesServiceProvider);
  return LocalNotificationRepository(preferencesService: prefs);
});

/// Pending in-app route decoded from a tapped notification payload.
class PendingNotificationRouteNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setRoute(String? route) {
    final safe = NotificationCategory.safeRouteFromPayload(route);
    if (safe != null) {
      state = safe;
    }
  }

  void clear() {
    state = null;
  }
}

final pendingNotificationRouteProvider =
    NotifierProvider<PendingNotificationRouteNotifier, String?>(
      PendingNotificationRouteNotifier.new,
    );

/// Live computed [NotificationContextSnapshot] derived strictly from existing
/// real progress providers (zero duplicated business logic).
final notificationContextProvider = Provider<NotificationContextSnapshot>((
  ref,
) {
  final now = ref.watch(clockProvider)();
  final todayKey = DateKey.fromLocalDate(now);

  final dailySessionAsync = ref.watch(dailySessionProvider);
  final reviewRecordsAsync = ref.watch(reviewRecordsProvider);
  final speakingAttemptsAsync = ref.watch(speakingAttemptsProvider);

  final isContextReady =
      !dailySessionAsync.isLoading &&
      !reviewRecordsAsync.isLoading &&
      !speakingAttemptsAsync.isLoading;

  final dailySession = dailySessionAsync.asData?.value;
  final dailyCompletedCount = dailySession?.completedCount ?? 0;
  final dailyTarget =
      dailySession?.totalCount ?? ThirtyDayChallengeState.dailyWordTarget;
  final dailyCompletedToday = dailySession?.isComplete ?? false;

  final reviewRecords = reviewRecordsAsync.asData?.value ?? const {};
  final scheduler = ref.watch(spacedRepetitionSchedulerProvider);
  var dueReviewCount = 0;
  DateTime? nextScheduledReviewAt;
  for (final record in reviewRecords.values) {
    final state = scheduler.classify(record: record, now: now);
    if (state == ReviewDueState.due || state == ReviewDueState.overdue) {
      dueReviewCount++;
    } else if (state == ReviewDueState.scheduled) {
      final candidate = record.nextReviewAt;
      if (candidate != null &&
          (nextScheduledReviewAt == null ||
              candidate.isBefore(nextScheduledReviewAt))) {
        nextScheduledReviewAt = candidate;
      }
    }
  }

  final speakingAttempts = speakingAttemptsAsync.asData?.value ?? const [];
  final speakingCompletedToday = speakingAttempts.any(
    (attempt) =>
        attempt.completed &&
        DateKey.fromLocalDate(attempt.timestamp) == todayKey,
  );

  final streakState = ref.watch(learningStreakProvider);
  final effectiveStreak = ref.watch(effectiveStreakProvider);
  final streakQualifiedToday = streakState.qualifyingDateKeys.contains(
    todayKey,
  );

  final weeklyChallenge = ref.watch(weeklyChallengeProvider);
  final thirtyDay = ref.watch(thirtyDayChallengeProvider);

  return NotificationContextSnapshot(
    isContextReady: isContextReady,
    dailyVocabCompletedCount: dailyCompletedCount,
    dailyVocabTarget: dailyTarget,
    dailyVocabCompletedToday: dailyCompletedToday,
    dueReviewCount: dueReviewCount,
    nextScheduledReviewAt: nextScheduledReviewAt,
    speakingCompletedToday: speakingCompletedToday,
    currentStreak: effectiveStreak.currentStreak,
    streakQualifiedToday: streakQualifiedToday,
    weeklyChallengeTitle: weeklyChallenge.definition.title,
    weeklyChallengeCurrent: weeklyChallenge.clampedCount,
    weeklyChallengeTarget: weeklyChallenge.targetCount,
    weeklyChallengeComplete: weeklyChallenge.isComplete,
    thirtyDayCompletedCount: thirtyDay.completedCount,
    thirtyDayTarget: ThirtyDayChallengeState.totalDays,
    thirtyDayCompletedToday: thirtyDay.hasCompletedOnDate(todayKey),
    thirtyDayComplete: thirtyDay.isComplete,
  );
});

/// UI state for notification preferences, live permission status, push token
/// registration state (never stores raw tokens), and the last reconciled
/// schedule.
class NotificationSettingsState {
  NotificationSettingsState({
    required this.preferences,
    this.permissionState = NotificationPermissionState.unknown,
    List<PlannedNotification> scheduled = const [],
    this.isBusy = false,
    this.pushAvailable = false,
    this.pushTokenRegistered = false,
  }) : scheduled = List<PlannedNotification>.unmodifiable(scheduled);

  final NotificationPreferences preferences;
  final NotificationPermissionState permissionState;
  final List<PlannedNotification> scheduled;
  final bool isBusy;
  final bool pushAvailable;
  final bool pushTokenRegistered;

  int get scheduledCount => scheduled.length;

  NotificationSettingsState copyWith({
    NotificationPreferences? preferences,
    NotificationPermissionState? permissionState,
    List<PlannedNotification>? scheduled,
    bool? isBusy,
    bool? pushAvailable,
    bool? pushTokenRegistered,
  }) {
    return NotificationSettingsState(
      preferences: preferences ?? this.preferences,
      permissionState: permissionState ?? this.permissionState,
      scheduled: scheduled ?? this.scheduled,
      isBusy: isBusy ?? this.isBusy,
      pushAvailable: pushAvailable ?? this.pushAvailable,
      pushTokenRegistered: pushTokenRegistered ?? this.pushTokenRegistered,
    );
  }
}

/// Outcome returned by [NotificationController.evaluateFirstLaunchPrompt].
enum FirstLaunchPromptAction { none, showRationale, autoEnableSilent }

/// Manages local notification preferences, permission lifecycle, FCM client
/// lifecycle, tap routing, timezone-aware reconciliation, first-launch
/// permission activation, and account-switch cleanup.
class NotificationController extends Notifier<NotificationSettingsState> {
  final Map<int, String> _lastScheduledSignatures = {};
  Future<void> _reconcileChain = Future<void>.value();
  Future<void>? _initFuture;
  Future<void>? _identitySwitchFuture;
  bool _initialized = false;
  bool _hasBuiltOnce = false;
  bool _switchingIdentity = false;
  bool _firstLaunchPromptInFlight = false;
  int _pushRelayIdCounter = 2000;

  @override
  NotificationSettingsState build() {
    final repo = ref.watch(notificationRepositoryProvider);
    final prefs = repo.readPreferencesSync();
    final isIdentitySwitch = _hasBuiltOnce;
    _hasBuiltOnce = true;
    _lastScheduledSignatures.clear();
    _firstLaunchPromptInFlight = false;

    // Automatically reconcile whenever real learning progress changes while
    // keeping notification business logic decoupled from platform APIs.
    ref.listen<NotificationContextSnapshot>(notificationContextProvider, (
      _,
      next,
    ) {
      if (_initialized && !_switchingIdentity && next.isContextReady) {
        unawaited(reconcile(contextOverride: next));
      }
    });

    if (isIdentitySwitch && _initialized) {
      // Serialize cleanup strictly before the new identity's alarms are
      // reconciled so no concurrent progress update can be wiped out or keep
      // stale alarms from the previous account/guest.
      _switchingIdentity = true;
      final completer = Completer<void>();
      _identitySwitchFuture = completer.future;
      _reconcileChain = _reconcileChain.then((_) async {
        try {
          if (!ref.mounted) return;
          ref.read(pendingNotificationRouteProvider.notifier).clear();
          await ref.read(pushMessagingServiceProvider).clearToken();
          await ref.read(notificationServiceProvider).cancelAllManaged();
          if (!ref.mounted) return;
          final service = ref.read(notificationServiceProvider);
          await service.refreshTimezone();
          final permission = await service.checkPermission(
            hasAskedBefore: state.preferences.hasAskedPermission,
          );
          if (!ref.mounted) return;
          state = state.copyWith(permissionState: permission);
          await _syncPushToken();
          await _reconcileUnlocked(forceReschedule: true);
        } catch (_) {
          // Keep account switch resilient even if platform channel fails.
        } finally {
          _switchingIdentity = false;
          if (!completer.isCompleted) completer.complete();
        }
      });
    }

    return NotificationSettingsState(
      preferences: prefs,
      pushAvailable: ref.read(pushMessagingServiceProvider).isAvailable,
    );
  }

  /// Initializes local notifications + optional FCM handlers, checks current
  /// permission state without prompting, handles cold-start tap payload, and
  /// reconciles scheduled reminders. Idempotent across concurrent callers.
  Future<void> initializeAndReconcile() {
    final inFlight = _initFuture;
    if (inFlight != null) return inFlight;
    if (_initialized) return refreshPermissionAndReconcile();
    final future = _runInitializeAndReconcile();
    _initFuture = future;
    return future.whenComplete(() {
      if (identical(_initFuture, future)) {
        _initFuture = null;
      }
    });
  }

  Future<void> _runInitializeAndReconcile() async {
    final service = ref.read(notificationServiceProvider);
    final pushService = ref.read(pushMessagingServiceProvider);
    await service.initialize(onNotificationTap: _handleNotificationPayload);
    await pushService.initialize(
      onForegroundMessage: _handleForegroundPush,
      onNotificationTap: _handleNotificationPayload,
      onTokenStateChanged: (hasToken) {
        if (ref.mounted) {
          state = state.copyWith(pushTokenRegistered: hasToken);
        }
      },
    );
    _initialized = true;

    final launchPayload = await service.consumeLaunchPayload();
    if (launchPayload != null) {
      _handleNotificationPayload(launchPayload);
    }

    if (ref.mounted) {
      state = state.copyWith(pushAvailable: pushService.isAvailable);
    }
    await refreshPermissionAndReconcile();
  }

  /// Evaluates whether the one-time post-onboarding notification rationale
  /// dialog should be presented for the active identity.
  ///
  /// Never prompts existing users who already enabled or explicitly disabled
  /// reminders, never prompts when permission is permanently denied or
  /// unavailable, and prevents concurrent duplicate dialogs.
  Future<FirstLaunchPromptAction> evaluateFirstLaunchPrompt() async {
    if (_firstLaunchPromptInFlight) return FirstLaunchPromptAction.none;
    _firstLaunchPromptInFlight = true;
    var keepLock = false;

    try {
      if (_initFuture != null) {
        await _initFuture;
      } else if (!_initialized) {
        await initializeAndReconcile();
      }
      final pendingSwitch = _identitySwitchFuture;
      if (pendingSwitch != null) {
        await pendingSwitch;
      }
      if (!ref.mounted) return FirstLaunchPromptAction.none;

      final prefs = state.preferences;
      if (prefs.hasShownFirstLaunchPrompt) {
        return FirstLaunchPromptAction.none;
      }

      // Preserve existing enabled/disabled decisions without showing a prompt.
      if (prefs.masterEnabled || prefs.hasAskedPermission) {
        await _persistFirstLaunchMarkerOnly();
        return FirstLaunchPromptAction.none;
      }

      final service = ref.read(notificationServiceProvider);
      final permission = await service.checkPermission(
        hasAskedBefore: prefs.hasAskedPermission,
      );
      if (!ref.mounted) return FirstLaunchPromptAction.none;
      state = state.copyWith(permissionState: permission);

      if (permission == NotificationPermissionState.unavailable) {
        return FirstLaunchPromptAction.none;
      }

      if (permission == NotificationPermissionState.permanentlyDenied) {
        await _persistFirstLaunchMarkerOnly();
        return FirstLaunchPromptAction.none;
      }

      if (permission == NotificationPermissionState.granted) {
        final updated = state.preferences.copyWith(
          masterEnabled: true,
          hasAskedPermission: true,
          hasShownFirstLaunchPrompt: true,
        );
        await ref.read(notificationRepositoryProvider).savePreferences(updated);
        if (!ref.mounted) return FirstLaunchPromptAction.none;
        state = state.copyWith(preferences: updated);
        await _syncPushToken();
        await reconcile(forceReschedule: true);
        return FirstLaunchPromptAction.autoEnableSilent;
      }

      keepLock = true;
      return FirstLaunchPromptAction.showRationale;
    } finally {
      if (!keepLock) {
        _firstLaunchPromptInFlight = false;
      }
    }
  }

  /// Releases the in-flight rationale guard if the host screen unmounts before
  /// the dialog could be shown.
  Future<void> cancelFirstLaunchPromptFlight() async {
    _firstLaunchPromptInFlight = false;
  }

  /// Completes the one-time post-onboarding rationale flow.
  ///
  /// When [accepted] is `false` (or dismissed), persists
  /// `hasShownFirstLaunchPrompt = true` while keeping `hasAskedPermission =
  /// false` so the learner can still enable reminders later in Settings.
  /// When [accepted] is `true`, requests OS permission, marks the flow shown,
  /// and automatically enables reminders + schedules eligible alarms if granted.
  Future<NotificationPermissionState?> finishFirstLaunchPrompt({
    required bool accepted,
  }) async {
    try {
      if (!ref.mounted) return null;
      if (!accepted) {
        await _persistFirstLaunchMarkerOnly();
        return null;
      }
      return await setMasterEnabled(true, markFirstLaunchPromptShown: true);
    } finally {
      _firstLaunchPromptInFlight = false;
    }
  }

  Future<void> _persistFirstLaunchMarkerOnly() async {
    final updated = state.preferences.copyWith(hasShownFirstLaunchPrompt: true);
    await ref.read(notificationRepositoryProvider).savePreferences(updated);
    if (ref.mounted) {
      state = state.copyWith(preferences: updated);
    }
  }

  void _handleForegroundPush(IncomingPushMessage message) {
    if (!ref.mounted) return;
    if (!state.preferences.masterEnabled || !state.permissionState.isGranted) {
      return;
    }
    final relayId = _pushRelayIdCounter++;
    if (_pushRelayIdCounter > 2999) _pushRelayIdCounter = 2000;
    unawaited(
      ref
          .read(notificationServiceProvider)
          .showNotification(
            id: relayId,
            category: message.category,
            title: message.title,
            body: message.body,
            payloadRoute: message.route ?? message.category.route,
          ),
    );
  }

  void _handleNotificationPayload(String? payload) {
    final safeRoute = NotificationCategory.safeRouteFromPayload(payload);
    if (safeRoute != null && ref.mounted) {
      ref.read(pendingNotificationRouteProvider.notifier).setRoute(safeRoute);
    }
  }

  /// Re-checks OS permission status and device timezone (e.g. after returning
  /// from system settings or travelling across timezones) and reconciles
  /// scheduled notifications accordingly.
  Future<void> refreshPermissionAndReconcile({
    bool forceReschedule = false,
  }) async {
    final service = ref.read(notificationServiceProvider);
    final tzChanged = await service.refreshTimezone();
    final permission = await service.checkPermission(
      hasAskedBefore: state.preferences.hasAskedPermission,
    );
    if (!ref.mounted) return;
    state = state.copyWith(permissionState: permission);
    await _syncPushToken();
    await reconcile(forceReschedule: forceReschedule || tzChanged);
  }

  Future<void> _syncPushToken() async {
    final shouldRegister =
        state.preferences.masterEnabled && state.permissionState.isGranted;
    final hasToken = await ref
        .read(pushMessagingServiceProvider)
        .syncTokenForOptIn(enabled: shouldRegister);
    if (ref.mounted) {
      state = state.copyWith(
        pushAvailable: ref.read(pushMessagingServiceProvider).isAvailable,
        pushTokenRegistered: hasToken,
      );
    }
  }

  /// Enables or disables notifications, requesting OS permission only if not
  /// yet granted and not permanently blocked. Returns the resulting
  /// [NotificationPermissionState].
  Future<NotificationPermissionState> setMasterEnabled(
    bool enabled, {
    bool markFirstLaunchPromptShown = true,
  }) async {
    if (!enabled) {
      final updated = state.preferences.copyWith(
        masterEnabled: false,
        hasShownFirstLaunchPrompt:
            markFirstLaunchPromptShown ||
            state.preferences.hasShownFirstLaunchPrompt,
      );
      await _persistAndReconcile(updated);
      await _syncPushToken();
      return state.permissionState;
    }

    state = state.copyWith(isBusy: true);
    try {
      final service = ref.read(notificationServiceProvider);
      var permission = await service.checkPermission(
        hasAskedBefore: state.preferences.hasAskedPermission,
      );
      var hasAsked = state.preferences.hasAskedPermission;

      if (!permission.isGranted &&
          permission != NotificationPermissionState.unavailable &&
          permission != NotificationPermissionState.permanentlyDenied) {
        permission = await service.requestPermission(hasAskedBefore: hasAsked);
        hasAsked = true;
      }

      final updated = state.preferences.copyWith(
        masterEnabled: permission.isGranted,
        hasAskedPermission: hasAsked,
        hasShownFirstLaunchPrompt:
            markFirstLaunchPromptShown ||
            state.preferences.hasShownFirstLaunchPrompt,
      );
      await ref.read(notificationRepositoryProvider).savePreferences(updated);
      if (!ref.mounted) return permission;
      state = state.copyWith(
        preferences: updated,
        permissionState: permission,
        isBusy: false,
      );
      await _syncPushToken();
      await reconcile(forceReschedule: true);
      return permission;
    } catch (_) {
      if (ref.mounted) {
        state = state.copyWith(isBusy: false);
      }
      return state.permissionState;
    }
  }

  Future<void> updatePreferences(NotificationPreferences updated) async {
    await _persistAndReconcile(updated);
  }

  Future<bool> openSystemSettings() {
    return ref
        .read(notificationServiceProvider)
        .openSystemNotificationSettings();
  }

  Future<void> _persistAndReconcile(NotificationPreferences updated) async {
    await ref.read(notificationRepositoryProvider).savePreferences(updated);
    if (!ref.mounted) return;
    state = state.copyWith(preferences: updated);
    await reconcile();
  }

  /// Serialized reconciliation cancelling obsolete reminders and scheduling or
  /// replacing desired reminders under stable IDs (`1001`–`1006`, zero
  /// duplicates).
  Future<void> reconcile({
    NotificationContextSnapshot? contextOverride,
    bool forceReschedule = false,
  }) {
    final completer = Completer<void>();
    _reconcileChain = _reconcileChain.then((_) async {
      try {
        await _reconcileUnlocked(
          contextOverride: contextOverride,
          forceReschedule: forceReschedule,
        );
      } finally {
        completer.complete();
      }
    });
    return completer.future;
  }

  Future<void> _reconcileUnlocked({
    NotificationContextSnapshot? contextOverride,
    bool forceReschedule = false,
  }) async {
    try {
      if (!ref.mounted) return;
      final NotificationContextSnapshot snapshot =
          contextOverride ?? ref.read(notificationContextProvider);
      // Avoid programming churned alarms on startup before local progress
      // providers finish loading.
      if (contextOverride == null &&
          !snapshot.isContextReady &&
          state.preferences.masterEnabled) {
        return;
      }

      final service = ref.read(notificationServiceProvider);
      final tzChanged = await service.refreshTimezone();
      final tzName = service.activeTimezoneName;
      final now = ref.read(clockProvider)();
      final desired = NotificationScheduler.buildSchedule(
        preferences: state.preferences,
        context: snapshot,
        permissionState: state.permissionState,
        now: now,
      );

      final desiredIds = desired.map((p) => p.id).toSet();
      for (final id in kManagedNotificationIds) {
        if (!desiredIds.contains(id)) {
          await service.cancel(id);
          _lastScheduledSignatures.remove(id);
        }
      }

      final mustReschedule = forceReschedule || tzChanged;
      for (final plan in desired) {
        final signature = plan.signatureForTimezone(tzName);
        final previousSignature = _lastScheduledSignatures[plan.id];
        if (mustReschedule || previousSignature != signature) {
          await service.schedule(plan);
          _lastScheduledSignatures[plan.id] = signature;
        }
      }

      if (ref.mounted) {
        state = state.copyWith(scheduled: desired);
      }
    } catch (_) {
      // Keep notification reconciliation non-fatal.
    }
  }
}

final notificationControllerProvider =
    NotifierProvider<NotificationController, NotificationSettingsState>(
      NotificationController.new,
    );
