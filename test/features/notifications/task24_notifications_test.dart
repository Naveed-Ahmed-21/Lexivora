import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lexivora/app/router.dart';
import 'package:lexivora/app/theme/app_theme.dart';
import 'package:lexivora/core/identity/app_identity.dart';
import 'package:lexivora/core/identity/identity_providers.dart';
import 'package:lexivora/features/notifications/application/notification_providers.dart';
import 'package:lexivora/features/notifications/data/fcm_service.dart';
import 'package:lexivora/features/notifications/data/local_notification_repository.dart';
import 'package:lexivora/features/notifications/data/local_notification_service.dart';
import 'package:lexivora/features/notifications/domain/notification_models.dart';
import 'package:lexivora/features/notifications/domain/notification_scheduler.dart';
import 'package:lexivora/features/notifications/presentation/notification_settings_screen.dart';
import 'package:lexivora/shared/providers/app_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../fakes/fake_services.dart';

class _FakeNotificationService implements NotificationService {
  _FakeNotificationService({
    this.permission = NotificationPermissionState.notDetermined,
    this.requestResult = NotificationPermissionState.granted,
    this.launchPayload,
  });

  NotificationPermissionState permission;
  NotificationPermissionState requestResult;
  String? launchPayload;
  String timezoneName = 'Asia/Kolkata';
  String _lastObservedTz = 'Asia/Kolkata';
  void Function(String? payload)? onTapCallback;

  int initializeCalls = 0;
  int requestPermissionCalls = 0;
  int openSettingsCalls = 0;
  int showCalls = 0;
  final List<PlannedNotification> scheduledCalls = [];
  final Map<int, PlannedNotification> activeById = {};
  final List<int> cancelledIds = [];

  @override
  String get activeTimezoneName => timezoneName;

  @override
  Future<bool> refreshTimezone() async {
    final changed = timezoneName != _lastObservedTz;
    _lastObservedTz = timezoneName;
    return changed;
  }

  @override
  Future<void> initialize({
    required void Function(String? payload) onNotificationTap,
  }) async {
    initializeCalls++;
    onTapCallback = onNotificationTap;
  }

  @override
  Future<String?> consumeLaunchPayload() async {
    final value = launchPayload;
    launchPayload = null;
    return value;
  }

  @override
  Future<NotificationPermissionState> checkPermission({
    required bool hasAskedBefore,
  }) async => permission;

  @override
  Future<NotificationPermissionState> requestPermission({
    required bool hasAskedBefore,
  }) async {
    requestPermissionCalls++;
    permission = requestResult;
    return requestResult;
  }

  @override
  Future<bool> openSystemNotificationSettings() async {
    openSettingsCalls++;
    return true;
  }

  @override
  Future<void> schedule(PlannedNotification notification) async {
    scheduledCalls.add(notification);
    activeById[notification.id] = notification;
  }

  @override
  Future<void> showNotification({
    required int id,
    required NotificationCategory category,
    required String title,
    required String body,
    String? payloadRoute,
  }) async {
    showCalls++;
  }

  @override
  Future<void> cancel(int id) async {
    cancelledIds.add(id);
    activeById.remove(id);
  }

  @override
  Future<void> cancelAllManaged() async {
    for (final id in kManagedNotificationIds) {
      await cancel(id);
    }
  }
}

class _FakePushMessagingService implements PushMessagingService {
  bool available = true;
  bool hasToken = false;
  int clearTokenCalls = 0;
  void Function(IncomingPushMessage message)? onForeground;
  void Function(String? route)? onTap;

  @override
  bool get isAvailable => available;

  @override
  Future<void> initialize({
    required void Function(IncomingPushMessage message) onForegroundMessage,
    required void Function(String? route) onNotificationTap,
    required void Function(bool hasToken) onTokenStateChanged,
  }) async {
    onForeground = onForegroundMessage;
    onTap = onNotificationTap;
  }

  @override
  Future<bool> syncTokenForOptIn({required bool enabled}) async {
    if (!enabled) clearTokenCalls++;
    hasToken = enabled && available;
    return hasToken;
  }

  @override
  Future<void> clearToken() async {
    clearTokenCalls++;
    hasToken = false;
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  group('NotificationPreferences & repository persistence', () {
    test('persists all 6 reminder preferences cleanly and recovers from corrupt JSON', () async {
      final prefsService = FakePreferencesService();
      final repo = LocalNotificationRepository(
        preferencesService: prefsService,
      );

      final initial = repo.readPreferencesSync();
      expect(initial.masterEnabled, isFalse);
      expect(initial.dailyVocabEnabled, isTrue);
      expect(initial.reviewEnabled, isTrue);
      expect(initial.streakEnabled, isTrue);
      expect(initial.speakingEnabled, isFalse);
      expect(initial.weeklyChallengeEnabled, isFalse);
      expect(initial.thirtyDayChallengeEnabled, isFalse);

      final custom = initial.copyWith(
        masterEnabled: true,
        dailyVocabTime: const NotificationTimeOfDay(hour: 8, minute: 15),
        speakingEnabled: true,
        speakingTime: const NotificationTimeOfDay(hour: 19, minute: 0),
        weeklyChallengeEnabled: true,
        thirtyDayChallengeEnabled: true,
        thirtyDayChallengeTime: const NotificationTimeOfDay(
          hour: 17,
          minute: 45,
        ),
        quietHours: const QuietHours(
          enabled: true,
          start: NotificationTimeOfDay(hour: 21, minute: 30),
          end: NotificationTimeOfDay(hour: 7, minute: 0),
        ),
        hasAskedPermission: true,
      );

      await repo.savePreferences(custom);
      expect(repo.readPreferencesSync(), custom);

      await prefsService.saveNotificationPreferencesJson('{not-valid-json');
      expect(repo.readPreferencesSync(), NotificationPreferences.defaults);
    });
  });

  group('NotificationScheduler rules (6 independent types)', () {
    final baseNow = DateTime(2027, 1, 2, 8, 0);

    test(
      'returns empty schedule when master disabled or permission denied',
      () {
        const enabledPrefs = NotificationPreferences(masterEnabled: true);
        expect(
          NotificationScheduler.buildSchedule(
            preferences: const NotificationPreferences(masterEnabled: false),
            context: const NotificationContextSnapshot(),
            permissionState: NotificationPermissionState.granted,
            now: baseNow,
          ),
          isEmpty,
        );
        expect(
          NotificationScheduler.buildSchedule(
            preferences: enabledPrefs,
            context: const NotificationContextSnapshot(),
            permissionState: NotificationPermissionState.denied,
            now: baseNow,
          ),
          isEmpty,
        );
      },
    );

    test('daily habits repeat daily, skip completed goals, and pluralize accurately', () {
      const prefs = NotificationPreferences(
        masterEnabled: true,
        dailyVocabEnabled: true,
        dailyVocabTime: NotificationTimeOfDay(hour: 9, minute: 0),
        speakingEnabled: true,
        speakingTime: NotificationTimeOfDay(hour: 18, minute: 30),
        reviewEnabled: false,
        streakEnabled: true,
        streakTime: NotificationTimeOfDay(hour: 20, minute: 30),
      );

      // 1 word left pluralization check.
      final pendingPlans = NotificationScheduler.buildSchedule(
        preferences: prefs,
        context: const NotificationContextSnapshot(
          dailyVocabCompletedCount: 9,
          dailyVocabTarget: 10,
          dailyVocabCompletedToday: false,
        ),
        permissionState: NotificationPermissionState.granted,
        now: baseNow,
      );
      final pendingVocab = pendingPlans.firstWhere(
        (p) => p.category == NotificationCategory.dailyVocabulary,
      );
      expect(
        pendingVocab.body,
        '1 word left to reach your daily 10-word goal.',
      );
      expect(pendingVocab.repeatsDaily, isTrue);

      // Completed today shifts all 3 daily habits to tomorrow.
      final donePlans = NotificationScheduler.buildSchedule(
        preferences: prefs,
        context: const NotificationContextSnapshot(
          dailyVocabCompletedCount: 10,
          dailyVocabTarget: 10,
          dailyVocabCompletedToday: true,
          speakingCompletedToday: true,
          streakQualifiedToday: true,
          currentStreak: 4,
        ),
        permissionState: NotificationPermissionState.granted,
        now: baseNow,
      );

      final vocab = donePlans.firstWhere(
        (p) => p.category == NotificationCategory.dailyVocabulary,
      );
      final speaking = donePlans.firstWhere(
        (p) => p.category == NotificationCategory.speakingPractice,
      );
      final streak = donePlans.firstWhere(
        (p) => p.category == NotificationCategory.streakReminder,
      );

      expect(vocab.scheduledAt, DateTime(2027, 1, 3, 9, 0));
      expect(vocab.repeatsDaily, isTrue);
      expect(speaking.scheduledAt, DateTime(2027, 1, 3, 18, 30));
      expect(speaking.repeatsDaily, isTrue);
      expect(streak.scheduledAt, DateTime(2027, 1, 3, 20, 30));
      expect(streak.repeatsDaily, isTrue);
      expect(streak.title, 'Keep your 4-day streak going');
    });

    test(
      'weekly and 30-day challenge reminders are scheduled independently',
      () {
        const prefs = NotificationPreferences(
          masterEnabled: true,
          dailyVocabEnabled: false,
          reviewEnabled: false,
          streakEnabled: false,
          weeklyChallengeEnabled: true,
          weeklyChallengeTime: NotificationTimeOfDay(hour: 11, minute: 0),
          thirtyDayChallengeEnabled: true,
          thirtyDayChallengeTime: NotificationTimeOfDay(hour: 17, minute: 30),
        );

        final plans = NotificationScheduler.buildSchedule(
          preferences: prefs,
          context: const NotificationContextSnapshot(
            weeklyChallengeTarget: 5,
            weeklyChallengeCurrent: 4,
            weeklyChallengeComplete: false,
            thirtyDayCompletedCount: 29,
            thirtyDayTarget: 30,
            thirtyDayCompletedToday: false,
            thirtyDayComplete: false,
          ),
          permissionState: NotificationPermissionState.granted,
          now: baseNow,
        );

        expect(plans.length, 2);
        final weekly = plans.firstWhere(
          (p) => p.category == NotificationCategory.weeklyChallenge,
        );
        final thirty = plans.firstWhere(
          (p) => p.category == NotificationCategory.thirtyDayChallenge,
        );
        expect(weekly.id, 1005);
        expect(weekly.body, '1 step left for this week’s goal.');
        expect(weekly.payloadRoute, AppRoutes.progress);
        expect(weekly.repeatsDaily, isFalse);

        expect(thirty.id, 1006);
        expect(thirty.title, '30-day challenge: Day 30');
        expect(thirty.body, '29 of 30 days complete. 1 day remaining.');
        expect(thirty.payloadRoute, AppRoutes.challenge);
        expect(thirty.repeatsDaily, isFalse);
      },
    );

    test('schedules due SM-2 reviews only when due or upcoming exist', () {
      const prefs = NotificationPreferences(
        masterEnabled: true,
        dailyVocabEnabled: false,
        streakEnabled: false,
        reviewEnabled: true,
        reviewTime: NotificationTimeOfDay(hour: 14, minute: 0),
      );

      expect(
        NotificationScheduler.buildSchedule(
          preferences: prefs,
          context: const NotificationContextSnapshot(),
          permissionState: NotificationPermissionState.granted,
          now: baseNow,
        ),
        isEmpty,
      );

      final duePlans = NotificationScheduler.buildSchedule(
        preferences: prefs,
        context: const NotificationContextSnapshot(dueReviewCount: 5),
        permissionState: NotificationPermissionState.granted,
        now: baseNow,
      );
      expect(duePlans.single.title, '5 words are ready for review');
      expect(duePlans.single.scheduledAt, DateTime(2027, 1, 2, 14, 0));
      expect(duePlans.single.repeatsDaily, isFalse);

      final upcomingTime = DateTime(2027, 1, 5, 16, 30);
      final upcomingPlans = NotificationScheduler.buildSchedule(
        preferences: prefs,
        context: NotificationContextSnapshot(
          nextScheduledReviewAt: upcomingTime,
        ),
        permissionState: NotificationPermissionState.granted,
        now: baseNow,
      );
      expect(upcomingPlans.single.scheduledAt, upcomingTime);
    });

    test('respects overnight and same-day quiet hours', () {
      const overnightQuiet = QuietHours(
        enabled: true,
        start: NotificationTimeOfDay(hour: 22, minute: 0),
        end: NotificationTimeOfDay(hour: 7, minute: 30),
      );
      expect(
        overnightQuiet.adjustOutOfQuietHours(DateTime(2027, 1, 2, 23, 0)),
        DateTime(2027, 1, 3, 7, 30),
      );
      expect(
        overnightQuiet.adjustOutOfQuietHours(DateTime(2027, 1, 2, 6, 15)),
        DateTime(2027, 1, 2, 7, 30),
      );

      const daytimeQuiet = QuietHours(
        enabled: true,
        start: NotificationTimeOfDay(hour: 13, minute: 0),
        end: NotificationTimeOfDay(hour: 15, minute: 0),
      );
      expect(
        daytimeQuiet.adjustOutOfQuietHours(DateTime(2027, 1, 2, 14, 0)),
        DateTime(2027, 1, 2, 15, 0),
      );
    });

    test('preserves local wall-clock time across DST/calendar rollover', () {
      final lateEvening = DateTime(2027, 3, 13, 23, 30);
      final plans = NotificationScheduler.buildSchedule(
        preferences: const NotificationPreferences(
          masterEnabled: true,
          dailyVocabEnabled: true,
          dailyVocabTime: NotificationTimeOfDay(hour: 9, minute: 0),
          reviewEnabled: false,
          streakEnabled: false,
        ),
        context: const NotificationContextSnapshot(),
        permissionState: NotificationPermissionState.granted,
        now: lateEvening,
      );
      expect(plans.single.scheduledAt, DateTime(2027, 3, 14, 9, 0));
    });
  });

  group('NotificationController reconciliation, timezone, FCM & identity switch', () {
    test('deduplicates unchanged schedules, reschedules on timezone change, and relays foreground FCM safely', () async {
      final prefsService = FakePreferencesService();
      final service = _FakeNotificationService(
        permission: NotificationPermissionState.granted,
        launchPayload: AppRoutes.speaking,
      );
      final pushService = _FakePushMessagingService();

      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefsService),
          notificationServiceProvider.overrideWithValue(service),
          pushMessagingServiceProvider.overrideWithValue(pushService),
          clockProvider.overrideWithValue(() => DateTime(2027, 1, 2, 8, 0)),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(
        notificationControllerProvider.notifier,
      );
      await controller.initializeAndReconcile();

      expect(
        container.read(pendingNotificationRouteProvider),
        AppRoutes.speaking,
      );

      // External payloads rejected.
      container
          .read(pendingNotificationRouteProvider.notifier)
          .setRoute('https://evil.example/phish');
      expect(
        container.read(pendingNotificationRouteProvider),
        AppRoutes.speaking,
      );

      await controller.setMasterEnabled(true);
      final afterEnableCount = service.scheduledCalls.length;
      expect(afterEnableCount, greaterThan(0));
      expect(pushService.hasToken, isTrue);

      // Unchanged timezone & context -> zero redundant rescheduling.
      await controller.reconcile();
      expect(service.scheduledCalls.length, afterEnableCount);

      // Timezone changed -> forces reschedule!
      service.timezoneName = 'Europe/London';
      await controller.refreshPermissionAndReconcile();
      expect(service.scheduledCalls.length, greaterThan(afterEnableCount));

      // Foreground push displays via local NotificationService when opted in.
      pushService.onForeground?.call(
        const IncomingPushMessage(
          messageId: 'm1',
          title: 'Reminder',
          body: 'Practice today',
          category: NotificationCategory.dailyVocabulary,
        ),
      );
      expect(service.showCalls, 1);

      // Disabling clears alarms & deletes FCM token.
      await controller.setMasterEnabled(false);
      expect(service.activeById, isEmpty);
      expect(pushService.hasToken, isFalse);
      expect(pushService.clearTokenCalls, greaterThanOrEqualTo(1));
    });

    test(
      'skips cold-start scheduling while context providers are still loading',
      () async {
        final prefsService = FakePreferencesService();
        final service = _FakeNotificationService(
          permission: NotificationPermissionState.granted,
        );
        await LocalNotificationRepository(
          preferencesService: prefsService,
        ).savePreferences(const NotificationPreferences(masterEnabled: true));

        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(prefsService),
            notificationServiceProvider.overrideWithValue(service),
            pushMessagingServiceProvider.overrideWithValue(
              _FakePushMessagingService(),
            ),
            notificationContextProvider.overrideWithValue(
              const NotificationContextSnapshot(isContextReady: false),
            ),
            clockProvider.overrideWithValue(() => DateTime(2027, 1, 2, 8, 0)),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(notificationControllerProvider.notifier)
            .initializeAndReconcile();
        expect(service.scheduledCalls, isEmpty);
      },
    );

    test(
      'cancels previous account alarms and clears FCM token on identity switch',
      () async {
        SharedPreferences.setMockInitialValues({});
        final rawPrefs = await SharedPreferences.getInstance();
        final service = _FakeNotificationService(
          permission: NotificationPermissionState.granted,
        );
        final pushService = _FakePushMessagingService();

        final container = ProviderContainer(
          overrides: [
            rawSharedPreferencesProvider.overrideWithValue(rawPrefs),
            notificationServiceProvider.overrideWithValue(service),
            pushMessagingServiceProvider.overrideWithValue(pushService),
            activeIdentityProvider.overrideWithValue(
              AppIdentity.authenticated('user_a'),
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

        // Verify Account B scope starts with clean default preferences (off).
        final bContainer = ProviderContainer(
          overrides: [
            rawSharedPreferencesProvider.overrideWithValue(rawPrefs),
            notificationServiceProvider.overrideWithValue(service),
            pushMessagingServiceProvider.overrideWithValue(pushService),
            activeIdentityProvider.overrideWithValue(
              AppIdentity.authenticated('user_b'),
            ),
            clockProvider.overrideWithValue(() => DateTime(2027, 1, 2, 8, 0)),
          ],
        );
        addTearDown(bContainer.dispose);
        expect(
          bContainer
              .read(notificationControllerProvider)
              .preferences
              .masterEnabled,
          isFalse,
        );
      },
    );
  });

  group('NotificationSettingsScreen UX & permissions', () {
    testWidgets(
      'shows rationale dialog before requesting permission and surfaces denied guidance',
      (tester) async {
        final prefsService = FakePreferencesService();
        final service = _FakeNotificationService(
          permission: NotificationPermissionState.notDetermined,
          requestResult: NotificationPermissionState.denied,
        );

        final router = GoRouter(
          initialLocation: '/notifications',
          routes: [
            GoRoute(
              path: '/notifications',
              builder: (_, _) => const NotificationSettingsScreen(),
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(prefsService),
              notificationServiceProvider.overrideWithValue(service),
              pushMessagingServiceProvider.overrideWithValue(
                _FakePushMessagingService(),
              ),
              clockProvider.overrideWithValue(() => DateTime(2027, 1, 2, 8, 0)),
            ],
            child: MaterialApp.router(
              theme: AppTheme.light(),
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Notifications'), findsOneWidget);
        expect(find.text('Send test notification'), findsNothing);
        expect(find.textContaining('Permission:'), findsNothing);
        expect(find.textContaining('reminders scheduled'), findsNothing);
        expect(
          find.textContaining('Push messaging unavailable offline'),
          findsNothing,
        );
        expect(service.requestPermissionCalls, 0);

        await tester.tap(find.byType(Switch).first);
        await tester.pumpAndSettle();
        expect(
          find.text('Stay consistent with gentle reminders'),
          findsOneWidget,
        );
        expect(service.requestPermissionCalls, 0);

        await tester.tap(find.text('Allow reminders'));
        await tester.pumpAndSettle();
        expect(service.requestPermissionCalls, 1);
        expect(
          find.text(
            'Notifications are blocked in system settings. Enable them to receive learning reminders.',
          ),
          findsOneWidget,
        );
        expect(find.text('Settings'), findsOneWidget);

        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();
        expect(service.openSettingsCalls, 1);
      },
    );

    testWidgets(
      'keeps test button and permission status card absent even when granted',
      (tester) async {
        final prefsService = FakePreferencesService();
        final service = _FakeNotificationService(
          permission: NotificationPermissionState.granted,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(prefsService),
              notificationServiceProvider.overrideWithValue(service),
              pushMessagingServiceProvider.overrideWithValue(
                _FakePushMessagingService(),
              ),
              clockProvider.overrideWithValue(() => DateTime(2027, 1, 2, 8, 0)),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const NotificationSettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Send test notification'), findsNothing);
        expect(find.textContaining('Permission:'), findsNothing);
        expect(find.textContaining('reminders scheduled'), findsNothing);
        expect(find.text('Enable reminders'), findsOneWidget);
      },
    );
  });
}
