import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../../app/theme/app_colors.dart';
import '../domain/notification_models.dart';

/// Platform abstraction for local-only notification scheduling and permissions.
abstract interface class NotificationService {
  /// Currently resolved IANA timezone identifier (e.g. `'Asia/Kolkata'`).
  String get activeTimezoneName;

  /// Initializes platform channels, notification categories, and timezone data.
  ///
  /// Must NOT trigger an OS permission prompt on first launch.
  Future<void> initialize({
    required void Function(String? payload) onNotificationTap,
  });

  /// Refreshes the device's local IANA timezone identifier.
  /// Returns `true` when the timezone changed since the previous check.
  Future<bool> refreshTimezone();

  /// Returns a notification payload that launched the app from a terminated
  /// state, if any.
  Future<String?> consumeLaunchPayload();

  /// Checks current OS authorization without prompting the user.
  Future<NotificationPermissionState> checkPermission({
    required bool hasAskedBefore,
  });

  /// Requests OS notification permission explicitly (only after explaining
  /// the benefit in UI).
  Future<NotificationPermissionState> requestPermission({
    required bool hasAskedBefore,
  });

  /// Opens the system notification settings screen for this app.
  Future<bool> openSystemNotificationSettings();

  /// Schedules or replaces [notification] using its stable ID in the current
  /// local timezone.
  Future<void> schedule(PlannedNotification notification);

  /// Displays an immediate local notification (used for foreground push relay).
  Future<void> showNotification({
    required int id,
    required NotificationCategory category,
    required String title,
    required String body,
    String? payloadRoute,
  });

  /// Cancels the scheduled notification with [id].
  Future<void> cancel(int id);

  /// Cancels every notification ID managed by Articulation.
  Future<void> cancelAllManaged();
}

/// Production [NotificationService] backed by `flutter_local_notifications`
/// and `timezone`.
class FlutterLocalNotificationService implements NotificationService {
  FlutterLocalNotificationService({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;
  bool _timezonesInitialized = false;
  String _activeTimezoneName = 'UTC';
  String? _pendingLaunchPayload;

  @override
  String get activeTimezoneName => _activeTimezoneName;

  bool get _isSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<bool> refreshTimezone() async {
    if (!_timezonesInitialized) {
      tz_data.initializeTimeZones();
      _timezonesInitialized = true;
    }

    if (!_isSupportedPlatform) return false;

    final previous = _activeTimezoneName;
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      final name = info.identifier.trim();
      if (name.isNotEmpty) {
        tz.setLocalLocation(tz.getLocation(name));
        _activeTimezoneName = name;
        return name != previous;
      }
    } catch (_) {
      if (_activeTimezoneName == 'UTC') {
        try {
          tz.setLocalLocation(tz.UTC);
        } catch (_) {
          // Keep plugin default.
        }
      }
    }
    return false;
  }

  @override
  Future<void> initialize({
    required void Function(String? payload) onNotificationTap,
  }) async {
    if (_initialized || !_isSupportedPlatform) return;

    try {
      await refreshTimezone();

      const androidSettings = AndroidInitializationSettings(
        'ic_stat_articulation',
      );
      final darwinCategories = NotificationCategory.values
          .map((category) => DarwinNotificationCategory(category.iosCategoryId))
          .toList(growable: false);
      final iosSettings = DarwinInitializationSettings(
        // Never prompt automatically on first launch; Settings explains the
        // benefit before calling requestPermission().
        requestAlertPermission: false,
        requestSoundPermission: false,
        requestBadgePermission: false,
        notificationCategories: darwinCategories,
      );

      final settings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );

      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (response) {
          onNotificationTap(response.payload);
        },
      );

      if (defaultTargetPlatform == TargetPlatform.android) {
        await _createAndroidChannels();
      }

      final launchDetails = await _plugin.getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp == true) {
        _pendingLaunchPayload = launchDetails?.notificationResponse?.payload;
      }

      _initialized = true;
    } on MissingPluginException {
      // Unsupported test/host environment.
    } on PlatformException {
      // Fail gracefully without blocking app launch.
    } catch (_) {
      // Fail gracefully without blocking app launch.
    }
  }

  Future<void> _createAndroidChannels() async {
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (androidPlugin == null) return;

    for (final category in NotificationCategory.values) {
      await androidPlugin.createNotificationChannel(
        AndroidNotificationChannel(
          category.channelId,
          category.channelName,
          description: category.channelDescription,
          importance: Importance.defaultImportance,
        ),
      );
    }
  }

  NotificationDetails _detailsFor(NotificationCategory category) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        category.channelId,
        category.channelName,
        channelDescription: category.channelDescription,
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
        icon: 'ic_stat_articulation',
        color: AppColors.primary,
      ),
      iOS: DarwinNotificationDetails(
        categoryIdentifier: category.iosCategoryId,
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );
  }

  @override
  Future<String?> consumeLaunchPayload() async {
    final payload = _pendingLaunchPayload;
    _pendingLaunchPayload = null;
    return payload;
  }

  @override
  Future<NotificationPermissionState> checkPermission({
    required bool hasAskedBefore,
  }) async {
    if (!_isSupportedPlatform) {
      return NotificationPermissionState.unavailable;
    }

    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidPlugin = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        final enabled = await androidPlugin?.areNotificationsEnabled();
        if (enabled == true) return NotificationPermissionState.granted;
        if (enabled == false) {
          return hasAskedBefore
              ? NotificationPermissionState.permanentlyDenied
              : NotificationPermissionState.notDetermined;
        }
        return NotificationPermissionState.unknown;
      }

      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final iosPlugin = _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        final options = await iosPlugin?.checkPermissions();
        if (options == null) return NotificationPermissionState.unknown;
        if (options.isEnabled || options.isProvisionalEnabled) {
          return NotificationPermissionState.granted;
        }
        return hasAskedBefore
            ? NotificationPermissionState.permanentlyDenied
            : NotificationPermissionState.notDetermined;
      }

      return NotificationPermissionState.unavailable;
    } on MissingPluginException {
      return NotificationPermissionState.unavailable;
    } on PlatformException {
      return NotificationPermissionState.unknown;
    }
  }

  @override
  Future<NotificationPermissionState> requestPermission({
    required bool hasAskedBefore,
  }) async {
    if (!_isSupportedPlatform) {
      return NotificationPermissionState.unavailable;
    }

    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidPlugin = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        final granted = await androidPlugin?.requestNotificationsPermission();
        if (granted == true) return NotificationPermissionState.granted;
        return hasAskedBefore
            ? NotificationPermissionState.permanentlyDenied
            : NotificationPermissionState.denied;
      }

      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final iosPlugin = _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        final granted = await iosPlugin?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        if (granted == true) return NotificationPermissionState.granted;
        return hasAskedBefore
            ? NotificationPermissionState.permanentlyDenied
            : NotificationPermissionState.denied;
      }

      return NotificationPermissionState.unavailable;
    } on MissingPluginException {
      return NotificationPermissionState.unavailable;
    } on PlatformException {
      return NotificationPermissionState.denied;
    }
  }

  @override
  Future<bool> openSystemNotificationSettings() async {
    if (!_isSupportedPlatform) return false;
    try {
      final opened = await _plugin.openAppNotificationSettings();
      return opened ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> schedule(PlannedNotification notification) async {
    if (!_isSupportedPlatform || !_initialized) return;

    await refreshTimezone();
    final localTz = tz.local;
    final scheduled = tz.TZDateTime(
      localTz,
      notification.scheduledAt.year,
      notification.scheduledAt.month,
      notification.scheduledAt.day,
      notification.scheduledAt.hour,
      notification.scheduledAt.minute,
      notification.scheduledAt.second,
    );
    final nowTz = tz.TZDateTime.now(localTz);
    if (!scheduled.isAfter(nowTz)) return;

    try {
      await _plugin.zonedSchedule(
        id: notification.id,
        title: notification.title,
        body: notification.body,
        scheduledDate: scheduled,
        notificationDetails: _detailsFor(notification.category),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: notification.repeatsDaily
            ? DateTimeComponents.time
            : null,
        payload: notification.payloadRoute,
      );
    } on MissingPluginException {
      // Ignore on unsupported hosts.
    } on PlatformException {
      // Ignore transient platform scheduling errors cleanly.
    }
  }

  @override
  Future<void> showNotification({
    required int id,
    required NotificationCategory category,
    required String title,
    required String body,
    String? payloadRoute,
  }) async {
    if (!_isSupportedPlatform || !_initialized) return;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: _detailsFor(category),
        payload: payloadRoute ?? category.route,
      );
    } on MissingPluginException {
      // Ignore on unsupported hosts.
    } on PlatformException {
      // Ignore cleanly.
    }
  }

  @override
  Future<void> cancel(int id) async {
    if (!_isSupportedPlatform || !_initialized) return;
    try {
      await _plugin.cancel(id: id);
    } on MissingPluginException {
      // Ignore on unsupported hosts.
    } on PlatformException {
      // Ignore safely.
    }
  }

  @override
  Future<void> cancelAllManaged() async {
    if (!_isSupportedPlatform || !_initialized) return;
    for (final id in kManagedNotificationIds) {
      await cancel(id);
    }
  }
}
