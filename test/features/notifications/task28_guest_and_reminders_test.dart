import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/app/router.dart';
import 'package:lexivora/core/identity/app_identity.dart';
import 'package:lexivora/core/identity/identity_providers.dart';
import 'package:lexivora/features/notifications/application/notification_providers.dart';
import 'package:lexivora/features/notifications/data/fcm_service.dart';
import 'package:lexivora/features/notifications/data/local_notification_repository.dart';
import 'package:lexivora/features/notifications/data/local_notification_service.dart';
import 'package:lexivora/features/notifications/domain/notification_models.dart';
import 'package:lexivora/features/notifications/domain/notification_scheduler.dart';
import 'package:lexivora/shared/providers/app_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _OfflineNotificationService implements NotificationService {
  NotificationPermissionState permission = NotificationPermissionState.granted;
  final List<String> events = [];
  final Map<int, PlannedNotification> activeById = {};

  @override
  String get activeTimezoneName => 'Asia/Kolkata';

  @override
  Future<bool> refreshTimezone() async => false;

  @override
  Future<void> initialize({
    required void Function(String? payload) onNotificationTap,
  }) async {}

  @override
  Future<String?> consumeLaunchPayload() async => null;

  @override
  Future<NotificationPermissionState> checkPermission({
    required bool hasAskedBefore,
  }) async => permission;

  @override
  Future<NotificationPermissionState> requestPermission({
    required bool hasAskedBefore,
  }) async => permission;

  @override
  Future<bool> openSystemNotificationSettings() async => true;

  @override
  Future<void> schedule(PlannedNotification notification) async {
    events.add('schedule:${notification.id}');
    activeById[notification.id] = notification;
  }

  @override
  Future<void> showNotification({
    required int id,
    required NotificationCategory category,
    required String title,
    required String body,
    String? payloadRoute,
  }) async {}

  @override
  Future<void> cancel(int id) async {
    events.add('cancel:$id');
    activeById.remove(id);
  }

  @override
  Future<void> cancelAllManaged() async {
    events.add('cancelAll');
    activeById.clear();
  }
}

class _UnavailablePushService implements PushMessagingService {
  int clearCalls = 0;

  @override
  bool get isAvailable => false;

  @override
  Future<void> initialize({
    required void Function(IncomingPushMessage message) onForegroundMessage,
    required void Function(String? route) onNotificationTap,
    required void Function(bool hasToken) onTokenStateChanged,
  }) async {}

  @override
  Future<bool> syncTokenForOptIn({required bool enabled}) async => false;

  @override
  Future<void> clearToken() async {
    clearCalls++;
  }

  @override
  Future<void> dispose() async {}
}

class _MutableIdentityNotifier extends Notifier<AppIdentity?> {
  _MutableIdentityNotifier(this._initial);

  final AppIdentity? _initial;

  @override
  AppIdentity? build() => _initial;

  void switchTo(AppIdentity? next) => state = next;
}

void main() {
  group('Task 28 — Guest local reminders & account switching isolation', () {
    test('guest schedules, persists, and keeps reminders working with FCM unavailable', () async {
      SharedPreferences.setMockInitialValues({});
      final rawPrefs = await SharedPreferences.getInstance();
      final service = _OfflineNotificationService();
      final push = _UnavailablePushService();
      final guestId = AppIdentity.guest('guest_local_1');

      final container = ProviderContainer(
        overrides: [
          rawSharedPreferencesProvider.overrideWithValue(rawPrefs),
          activeIdentityProvider.overrideWithValue(guestId),
          notificationServiceProvider.overrideWithValue(service),
          pushMessagingServiceProvider.overrideWithValue(push),
          notificationContextProvider.overrideWithValue(
            const NotificationContextSnapshot(
              dailyVocabCompletedCount: 3,
              dailyVocabTarget: 10,
              dueReviewCount: 2,
              speakingCompletedToday: false,
              currentStreak: 4,
            ),
          ),
          clockProvider.overrideWithValue(() => DateTime(2027, 1, 2, 8, 0)),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(
        notificationControllerProvider.notifier,
      );
      await controller.initializeAndReconcile();
      await controller.setMasterEnabled(true);
      await controller.updatePreferences(
        container
            .read(notificationControllerProvider)
            .preferences
            .copyWith(speakingEnabled: true),
      );

      expect(
        service.activeById.keys,
        containsAll([
          NotificationCategory.dailyVocabulary.id,
          NotificationCategory.reviewDue.id,
          NotificationCategory.speakingPractice.id,
          NotificationCategory.streakReminder.id,
        ]),
      );

      // Simulate full app restart under the same guest identity.
      final restarted = ProviderContainer(
        overrides: [
          rawSharedPreferencesProvider.overrideWithValue(rawPrefs),
          activeIdentityProvider.overrideWithValue(guestId),
          notificationServiceProvider.overrideWithValue(service),
          pushMessagingServiceProvider.overrideWithValue(push),
          notificationContextProvider.overrideWithValue(
            const NotificationContextSnapshot(
              dailyVocabCompletedCount: 3,
              dailyVocabTarget: 10,
              dueReviewCount: 2,
            ),
          ),
          clockProvider.overrideWithValue(() => DateTime(2027, 1, 2, 8, 5)),
        ],
      );
      addTearDown(restarted.dispose);

      final restartedState = restarted.read(notificationControllerProvider);
      expect(restartedState.preferences.masterEnabled, isTrue);
      expect(restartedState.preferences.speakingEnabled, isTrue);
    });

    test('serializes guest -> auth -> logout -> guest switch without losing guest prefs or leaking alarms', () async {
      SharedPreferences.setMockInitialValues({});
      final rawPrefs = await SharedPreferences.getInstance();
      final service = _OfflineNotificationService();
      final push = _UnavailablePushService();
      final guest = AppIdentity.guest('guest_switch_1');
      final userA = AppIdentity.authenticated('uid_switch_a');

      final identityProvider =
          NotifierProvider<_MutableIdentityNotifier, AppIdentity?>(
            () => _MutableIdentityNotifier(guest),
          );

      final container = ProviderContainer(
        overrides: [
          rawSharedPreferencesProvider.overrideWithValue(rawPrefs),
          activeIdentityProvider.overrideWith(
            (ref) => ref.watch(identityProvider),
          ),
          notificationServiceProvider.overrideWithValue(service),
          pushMessagingServiceProvider.overrideWithValue(push),
          notificationContextProvider.overrideWithValue(
            const NotificationContextSnapshot(dueReviewCount: 0),
          ),
          clockProvider.overrideWithValue(() => DateTime(2027, 1, 2, 8, 0)),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(
        notificationControllerProvider.notifier,
      );
      await controller.initializeAndReconcile();
      await controller.setMasterEnabled(true);
      expect(service.activeById, isNotEmpty);

      // Switch guest -> authenticated account (fresh account defaults off).
      service.events.clear();
      container.read(identityProvider.notifier).switchTo(userA);
      await container.read(notificationControllerProvider.notifier).reconcile();
      await Future<void>.delayed(Duration.zero);

      expect(push.clearCalls, greaterThanOrEqualTo(1));
      expect(service.events.first, 'cancelAll');
      expect(
        container
            .read(notificationControllerProvider)
            .preferences
            .masterEnabled,
        isFalse,
      );
      expect(service.activeById, isEmpty);

      // Enable a custom preference for user A only.
      await container
          .read(notificationControllerProvider.notifier)
          .updatePreferences(
            container
                .read(notificationControllerProvider)
                .preferences
                .copyWith(weeklyChallengeEnabled: true),
          );

      // Logout -> empty scope clears active alarms while preserving guest & user A.
      container.read(identityProvider.notifier).switchTo(null);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(service.activeById, isEmpty);

      // Resume guest -> guest settings are intact and do NOT inherit user A's flag.
      container.read(identityProvider.notifier).switchTo(guest);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final restoredGuest = container
          .read(notificationControllerProvider)
          .preferences;
      expect(restoredGuest.masterEnabled, isTrue);
      expect(restoredGuest.weeklyChallengeEnabled, isFalse);

      // Re-verify persisted storage directly for guest.
      final savedGuest = LocalNotificationRepository(
        preferencesService: container.read(preferencesServiceProvider),
      ).readPreferencesSync();
      expect(savedGuest.masterEnabled, isTrue);
    });
  });

  group('Task 28 — All 6 reminder types, dynamic copy, and routes', () {
    test('schedules all 6 reminders accurately when incomplete and omits completed/empty ones', () {
      final now = DateTime(2027, 1, 2, 8, 0);
      const allEnabled = NotificationPreferences(
        masterEnabled: true,
        dailyVocabEnabled: true,
        reviewEnabled: true,
        speakingEnabled: true,
        streakEnabled: true,
        weeklyChallengeEnabled: true,
        thirtyDayChallengeEnabled: true,
      );

      final incompletePlans = NotificationScheduler.buildSchedule(
        preferences: allEnabled,
        context: const NotificationContextSnapshot(
          dailyVocabCompletedCount: 4,
          dailyVocabTarget: 10,
          dueReviewCount: 3,
          speakingCompletedToday: false,
          currentStreak: 5,
          weeklyChallengeTitle: 'Complete 3 speaking sessions',
          weeklyChallengeCurrent: 1,
          weeklyChallengeTarget: 3,
          thirtyDayCompletedCount: 6,
          thirtyDayTarget: 30,
        ),
        permissionState: NotificationPermissionState.granted,
        now: now,
      );

      expect(incompletePlans, hasLength(6));
      final byCategory = {for (final p in incompletePlans) p.category: p};

      expect(
        byCategory[NotificationCategory.dailyVocabulary]!.body,
        contains('6 words left'),
      );
      expect(
        byCategory[NotificationCategory.dailyVocabulary]!.payloadRoute,
        AppRoutes.today,
      );

      expect(
        byCategory[NotificationCategory.reviewDue]!.title,
        '3 words are ready for review',
      );
      expect(
        byCategory[NotificationCategory.reviewDue]!.payloadRoute,
        AppRoutes.flashcards,
      );

      expect(
        byCategory[NotificationCategory.speakingPractice]!.payloadRoute,
        AppRoutes.speaking,
      );

      expect(
        byCategory[NotificationCategory.streakReminder]!.title,
        'Keep your 5-day streak going',
      );
      expect(
        byCategory[NotificationCategory.streakReminder]!.payloadRoute,
        AppRoutes.today,
      );

      expect(
        byCategory[NotificationCategory.weeklyChallenge]!.title,
        'Complete 3 speaking sessions',
      );
      expect(
        byCategory[NotificationCategory.weeklyChallenge]!.body,
        '2 steps left for this week’s goal.',
      );
      expect(
        byCategory[NotificationCategory.weeklyChallenge]!.payloadRoute,
        AppRoutes.progress,
      );

      expect(
        byCategory[NotificationCategory.thirtyDayChallenge]!.title,
        '30-day challenge: Day 7',
      );
      expect(
        byCategory[NotificationCategory.thirtyDayChallenge]!.body,
        contains('24 days remaining.'),
      );
      expect(
        byCategory[NotificationCategory.thirtyDayChallenge]!.payloadRoute,
        AppRoutes.challenge,
      );

      // Completed / empty state: review, weekly, and 30-day omitted; repeating
      // daily/speaking/streak shift to tomorrow.
      final completedPlans = NotificationScheduler.buildSchedule(
        preferences: allEnabled,
        context: const NotificationContextSnapshot(
          dailyVocabCompletedCount: 10,
          dailyVocabTarget: 10,
          dailyVocabCompletedToday: true,
          dueReviewCount: 0,
          speakingCompletedToday: true,
          currentStreak: 0,
          streakQualifiedToday: true,
          weeklyChallengeComplete: true,
          weeklyChallengeCurrent: 3,
          weeklyChallengeTarget: 3,
          thirtyDayCompletedCount: 30,
          thirtyDayTarget: 30,
          thirtyDayComplete: true,
        ),
        permissionState: NotificationPermissionState.granted,
        now: now,
      );

      final completedByCategory = {
        for (final p in completedPlans) p.category: p,
      };
      expect(
        completedByCategory.containsKey(NotificationCategory.reviewDue),
        isFalse,
      );
      expect(
        completedByCategory.containsKey(NotificationCategory.weeklyChallenge),
        isFalse,
      );
      expect(
        completedByCategory.containsKey(
          NotificationCategory.thirtyDayChallenge,
        ),
        isFalse,
      );
      expect(
        completedByCategory[NotificationCategory.dailyVocabulary]!
            .scheduledAt
            .day,
        3,
      );
      expect(
        completedByCategory[NotificationCategory.speakingPractice]!
            .scheduledAt
            .day,
        3,
      );
      expect(
        completedByCategory[NotificationCategory.streakReminder]!
            .scheduledAt
            .day,
        3,
      );
      // Zero streak avoids false streak claim.
      expect(
        completedByCategory[NotificationCategory.streakReminder]!.title,
        'Keep your daily learning habit alive',
      );
    });
  });
}
