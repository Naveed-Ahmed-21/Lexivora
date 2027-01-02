import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lexivora/app/main_shell.dart';
import 'package:lexivora/app/router.dart';
import 'package:lexivora/app/theme/app_theme.dart';
import 'package:lexivora/core/identity/app_identity.dart';
import 'package:lexivora/core/identity/identity_providers.dart';
import 'package:lexivora/features/notifications/application/notification_providers.dart';
import 'package:lexivora/features/notifications/data/fcm_service.dart';
import 'package:lexivora/features/notifications/data/local_notification_repository.dart';
import 'package:lexivora/features/notifications/data/local_notification_service.dart';
import 'package:lexivora/features/notifications/domain/notification_models.dart';
import 'package:lexivora/features/splash/presentation/splash_screen.dart';
import 'package:lexivora/shared/providers/app_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../fakes/fake_services.dart';

class _TestNotificationService implements NotificationService {
  _TestNotificationService({
    this.permission = NotificationPermissionState.notDetermined,
    this.requestResult = NotificationPermissionState.granted,
  });

  NotificationPermissionState permission;
  NotificationPermissionState requestResult;
  int requestPermissionCalls = 0;
  int openSettingsCalls = 0;
  int initializeCalls = 0;
  final Map<int, PlannedNotification> activeById = {};
  final List<PlannedNotification> scheduledCalls = [];

  @override
  String get activeTimezoneName => 'Asia/Kolkata';

  @override
  Future<bool> refreshTimezone() async => false;

  @override
  Future<void> initialize({
    required void Function(String? payload) onNotificationTap,
  }) async {
    initializeCalls++;
  }

  @override
  Future<String?> consumeLaunchPayload() async => null;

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
  }) async {}

  @override
  Future<void> cancel(int id) async {
    activeById.remove(id);
  }

  @override
  Future<void> cancelAllManaged() async {
    activeById.clear();
  }
}

class _TestPushService implements PushMessagingService {
  int enabledSyncCalls = 0;
  int disabledSyncCalls = 0;

  @override
  bool get isAvailable => true;

  @override
  Future<void> initialize({
    required void Function(IncomingPushMessage message) onForegroundMessage,
    required void Function(String? route) onNotificationTap,
    required void Function(bool hasToken) onTokenStateChanged,
  }) async {}

  @override
  Future<bool> syncTokenForOptIn({required bool enabled}) async {
    if (enabled) {
      enabledSyncCalls++;
    } else {
      disabledSyncCalls++;
    }
    return enabled;
  }

  @override
  Future<void> clearToken() async {}

  @override
  Future<void> dispose() async {}
}

Widget _buildMainShellApp({
  required FakePreferencesService prefsService,
  required _TestNotificationService service,
  required _TestPushService pushService,
  NotificationContextSnapshot contextSnapshot =
      const NotificationContextSnapshot(dueReviewCount: 0),
  DateTime? now,
}) {
  final router = GoRouter(
    initialLocation: AppRoutes.today,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => MainShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.today,
                builder: (_, _) => const Scaffold(body: Text('Today Body')),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.vocabulary,
                builder: (_, _) => const Scaffold(body: Text('Vocab Body')),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.practice,
                builder: (_, _) => const Scaffold(body: Text('Practice Body')),
              ),
            ],
          ),
        ],
      ),
    ],
  );

  return ProviderScope(
    overrides: [
      preferencesServiceProvider.overrideWithValue(prefsService),
      notificationServiceProvider.overrideWithValue(service),
      pushMessagingServiceProvider.overrideWithValue(pushService),
      notificationContextProvider.overrideWithValue(contextSnapshot),
      clockProvider.overrideWithValue(() => now ?? DateTime(2027, 1, 2, 8, 0)),
    ],
    child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
  );
}

void main() {
  group('Task 27 upgrade migration & persistence', () {
    test(
      'pre-Task-27 saved preferences default hasShownFirstLaunchPrompt to true',
      () {
        final legacyDisabledJson = jsonEncode({
          'masterEnabled': false,
          'dailyVocabEnabled': true,
          'reviewEnabled': true,
          'streakEnabled': true,
          'hasAskedPermission': true,
        });
        final legacyDisabled = NotificationPreferences.tryFromJson(
          legacyDisabledJson,
        );
        expect(legacyDisabled.masterEnabled, isFalse);
        expect(legacyDisabled.hasAskedPermission, isTrue);
        expect(legacyDisabled.hasShownFirstLaunchPrompt, isTrue);

        final legacyEnabledJson = jsonEncode({
          'masterEnabled': true,
          'speakingEnabled': true,
          'hasAskedPermission': true,
        });
        final legacyEnabled = NotificationPreferences.tryFromJson(
          legacyEnabledJson,
        );
        expect(legacyEnabled.masterEnabled, isTrue);
        expect(legacyEnabled.speakingEnabled, isTrue);
        expect(legacyEnabled.hasShownFirstLaunchPrompt, isTrue);
      },
    );

    test('fresh defaults have hasShownFirstLaunchPrompt = false', () {
      const defaults = NotificationPreferences.defaults;
      expect(defaults.masterEnabled, isFalse);
      expect(defaults.hasAskedPermission, isFalse);
      expect(defaults.hasShownFirstLaunchPrompt, isFalse);
      expect(defaults.dailyVocabEnabled, isTrue);
      expect(defaults.reviewEnabled, isTrue);
      expect(defaults.streakEnabled, isTrue);
      expect(defaults.speakingEnabled, isFalse);
      expect(defaults.weeklyChallengeEnabled, isFalse);
      expect(defaults.thirtyDayChallengeEnabled, isFalse);
    });
  });

  group('Task 27 first-launch controller flow', () {
    test(
      'prevents duplicate rationale prompts when evaluated concurrently',
      () async {
        final prefs = FakePreferencesService();
        final service = _TestNotificationService();
        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(prefs),
            notificationServiceProvider.overrideWithValue(service),
            pushMessagingServiceProvider.overrideWithValue(_TestPushService()),
            clockProvider.overrideWithValue(() => DateTime(2027, 1, 2, 8, 0)),
          ],
        );
        addTearDown(container.dispose);

        final controller = container.read(
          notificationControllerProvider.notifier,
        );
        final results = await Future.wait([
          controller.evaluateFirstLaunchPrompt(),
          controller.evaluateFirstLaunchPrompt(),
        ]);
        expect(
          results.where((r) => r == FirstLaunchPromptAction.showRationale),
          hasLength(1),
        );
        expect(service.initializeCalls, 1);
      },
    );

    test('silently enables reminders when OS permission is already granted on fresh user', () async {
      final prefs = FakePreferencesService();
      final service = _TestNotificationService(
        permission: NotificationPermissionState.granted,
      );
      final push = _TestPushService();
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          notificationServiceProvider.overrideWithValue(service),
          pushMessagingServiceProvider.overrideWithValue(push),
          notificationContextProvider.overrideWithValue(
            const NotificationContextSnapshot(dueReviewCount: 0),
          ),
          clockProvider.overrideWithValue(() => DateTime(2027, 1, 2, 8, 0)),
        ],
      );
      addTearDown(container.dispose);

      final action = await container
          .read(notificationControllerProvider.notifier)
          .evaluateFirstLaunchPrompt();
      expect(action, FirstLaunchPromptAction.autoEnableSilent);
      expect(service.requestPermissionCalls, 0);

      final saved = LocalNotificationRepository(preferencesService: prefs)
          .readPreferencesSync();
      expect(saved.masterEnabled, isTrue);
      expect(saved.hasAskedPermission, isTrue);
      expect(saved.hasShownFirstLaunchPrompt, isTrue);
      expect(
        service.activeById.containsKey(NotificationCategory.dailyVocabulary.id),
        isTrue,
      );
      expect(
        service.activeById.containsKey(NotificationCategory.streakReminder.id),
        isTrue,
      );
      expect(
        service.activeById.containsKey(NotificationCategory.reviewDue.id),
        isFalse,
      );
      expect(push.enabledSyncCalls, greaterThanOrEqualTo(1));
    });

    test('does not re-enable or prompt existing user who explicitly disabled reminders', () async {
      final prefs = FakePreferencesService();
      await LocalNotificationRepository(preferencesService: prefs)
          .savePreferences(
            const NotificationPreferences(
              masterEnabled: false,
              hasAskedPermission: true,
              hasShownFirstLaunchPrompt: true,
            ),
          );
      final service = _TestNotificationService(
        permission: NotificationPermissionState.granted,
      );
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          notificationServiceProvider.overrideWithValue(service),
          pushMessagingServiceProvider.overrideWithValue(_TestPushService()),
          clockProvider.overrideWithValue(() => DateTime(2027, 1, 2, 8, 0)),
        ],
      );
      addTearDown(container.dispose);

      final action = await container
          .read(notificationControllerProvider.notifier)
          .evaluateFirstLaunchPrompt();
      expect(action, FirstLaunchPromptAction.none);
      expect(service.requestPermissionCalls, 0);
      expect(
        container
            .read(notificationControllerProvider)
            .preferences
            .masterEnabled,
        isFalse,
      );
      expect(service.activeById, isEmpty);
    });

    test(
      'never prompts for permanently denied permission and marks prompt shown',
      () async {
        final prefs = FakePreferencesService();
        final service = _TestNotificationService(
          permission: NotificationPermissionState.permanentlyDenied,
        );
        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(prefs),
            notificationServiceProvider.overrideWithValue(service),
            pushMessagingServiceProvider.overrideWithValue(_TestPushService()),
            clockProvider.overrideWithValue(() => DateTime(2027, 1, 2, 8, 0)),
          ],
        );
        addTearDown(container.dispose);

        final action = await container
            .read(notificationControllerProvider.notifier)
            .evaluateFirstLaunchPrompt();
        expect(action, FirstLaunchPromptAction.none);
        expect(service.requestPermissionCalls, 0);
        final saved = LocalNotificationRepository(preferencesService: prefs)
            .readPreferencesSync();
        expect(saved.hasShownFirstLaunchPrompt, isTrue);
        expect(saved.masterEnabled, isFalse);
      },
    );

    test('keeps first-launch prompt state isolated per account', () async {
      SharedPreferences.setMockInitialValues({});
      final rawPrefs = await SharedPreferences.getInstance();
      final service = _TestNotificationService(
        permission: NotificationPermissionState.notDetermined,
        requestResult: NotificationPermissionState.granted,
      );

      final containerA = ProviderContainer(
        overrides: [
          rawSharedPreferencesProvider.overrideWithValue(rawPrefs),
          notificationServiceProvider.overrideWithValue(service),
          pushMessagingServiceProvider.overrideWithValue(_TestPushService()),
          activeIdentityProvider.overrideWithValue(
            AppIdentity.authenticated('user_a'),
          ),
          clockProvider.overrideWithValue(() => DateTime(2027, 1, 2, 8, 0)),
        ],
      );
      addTearDown(containerA.dispose);

      final actionA = await containerA
          .read(notificationControllerProvider.notifier)
          .evaluateFirstLaunchPrompt();
      expect(actionA, FirstLaunchPromptAction.showRationale);
      await containerA
          .read(notificationControllerProvider.notifier)
          .finishFirstLaunchPrompt(accepted: false);

      expect(
        containerA
            .read(notificationControllerProvider)
            .preferences
            .hasShownFirstLaunchPrompt,
        isTrue,
      );

      final containerB = ProviderContainer(
        overrides: [
          rawSharedPreferencesProvider.overrideWithValue(rawPrefs),
          notificationServiceProvider.overrideWithValue(service),
          pushMessagingServiceProvider.overrideWithValue(_TestPushService()),
          activeIdentityProvider.overrideWithValue(
            AppIdentity.authenticated('user_b'),
          ),
          clockProvider.overrideWithValue(() => DateTime(2027, 1, 2, 8, 0)),
        ],
      );
      addTearDown(containerB.dispose);

      expect(
        containerB
            .read(notificationControllerProvider)
            .preferences
            .hasShownFirstLaunchPrompt,
        isFalse,
      );
    });
  });

  group('Task 27 MainShell first-launch widget flow', () {
    testWidgets(
      'shows rationale before OS prompt, enables master & schedules eligible reminders on grant',
      (tester) async {
        final prefs = FakePreferencesService();
        final service = _TestNotificationService(
          permission: NotificationPermissionState.notDetermined,
          requestResult: NotificationPermissionState.granted,
        );
        final push = _TestPushService();

        await tester.pumpWidget(
          _buildMainShellApp(
            prefsService: prefs,
            service: service,
            pushService: push,
            contextSnapshot: const NotificationContextSnapshot(
              dueReviewCount: 0,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Stay consistent with gentle reminders'),
          findsOneWidget,
        );
        expect(service.requestPermissionCalls, 0);

        await tester.tap(find.text('Allow reminders'));
        await tester.pumpAndSettle();

        expect(service.requestPermissionCalls, 1);
        final saved = LocalNotificationRepository(preferencesService: prefs)
            .readPreferencesSync();
        expect(saved.masterEnabled, isTrue);
        expect(saved.hasAskedPermission, isTrue);
        expect(saved.hasShownFirstLaunchPrompt, isTrue);
        expect(
          service.activeById.containsKey(
            NotificationCategory.dailyVocabulary.id,
          ),
          isTrue,
        );
        expect(
          service.activeById.containsKey(
            NotificationCategory.streakReminder.id,
          ),
          isTrue,
        );
        // No due reviews -> review reminder must not be scheduled.
        expect(
          service.activeById.containsKey(NotificationCategory.reviewDue.id),
          isFalse,
        );
      },
    );

    testWidgets(
      'declining rationale persists marker, leaves hasAskedPermission false, and never re-prompts',
      (tester) async {
        final prefs = FakePreferencesService();
        final service = _TestNotificationService(
          permission: NotificationPermissionState.notDetermined,
        );

        await tester.pumpWidget(
          _buildMainShellApp(
            prefsService: prefs,
            service: service,
            pushService: _TestPushService(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Not now'));
        await tester.pumpAndSettle();

        expect(service.requestPermissionCalls, 0);
        final saved = LocalNotificationRepository(preferencesService: prefs)
            .readPreferencesSync();
        expect(saved.hasShownFirstLaunchPrompt, isTrue);
        expect(saved.hasAskedPermission, isFalse);
        expect(saved.masterEnabled, isFalse);

        // Simulate app restart with same persisted prefs.
        await tester.pumpWidget(
          KeyedSubtree(
            key: UniqueKey(),
            child: _buildMainShellApp(
              prefsService: prefs,
              service: service,
              pushService: _TestPushService(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Stay consistent with gentle reminders'),
          findsNothing,
        );
      },
    );

    testWidgets(
      'denying OS permission shows Settings guidance Snackbar and persists denial',
      (tester) async {
        final prefs = FakePreferencesService();
        final service = _TestNotificationService(
          permission: NotificationPermissionState.notDetermined,
          requestResult: NotificationPermissionState.denied,
        );

        await tester.pumpWidget(
          _buildMainShellApp(
            prefsService: prefs,
            service: service,
            pushService: _TestPushService(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Allow reminders'));
        await tester.pumpAndSettle();

        expect(service.requestPermissionCalls, 1);
        expect(
          find.text(
            'Notifications are blocked in system settings. Enable them to receive learning reminders.',
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();
        expect(service.openSettingsCalls, 1);

        final saved = LocalNotificationRepository(preferencesService: prefs)
            .readPreferencesSync();
        expect(saved.masterEnabled, isFalse);
        expect(saved.hasAskedPermission, isTrue);
        expect(saved.hasShownFirstLaunchPrompt, isTrue);
      },
    );

    testWidgets(
      'splash screen does not trigger notification rationale dialog',
      (tester) async {
        final prefs = FakePreferencesService();
        final service = _TestNotificationService(
          permission: NotificationPermissionState.notDetermined,
        );
        final router = GoRouter(
          initialLocation: AppRoutes.splash,
          routes: [
            GoRoute(
              path: AppRoutes.splash,
              builder: (_, _) =>
                  const SplashScreen(transitionDelay: Duration(seconds: 10)),
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(prefs),
              notificationServiceProvider.overrideWithValue(service),
              pushMessagingServiceProvider.overrideWithValue(
                _TestPushService(),
              ),
            ],
            child: MaterialApp.router(
              theme: AppTheme.light(),
              routerConfig: router,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));

        expect(
          find.text('Stay consistent with gentle reminders'),
          findsNothing,
        );
        expect(service.requestPermissionCalls, 0);
      },
    );
  });
}
